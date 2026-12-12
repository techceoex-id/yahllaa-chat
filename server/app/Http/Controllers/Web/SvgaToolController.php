<?php

namespace App\Http\Controllers\Web;

use Illuminate\Http\Request;
use Illuminate\Http\Response;

/**
 * A small public tool: a picture (png, jpg, webp, gif) becomes an .svga file the app can play.
 * An SVGA is a zip holding movie.bin: a protobuf MovieEntity with the picture bytes inside it, one sprite
 * and one frame at the picture's own size. Written by hand here because the server has no SVGA exporter.
 */
class SvgaToolController
{
    private const MAX_KB = 10240;

    public function form(Request $request): Response
    {
        return $this->page($request->query('error'));
    }

    public function convert(Request $request): Response
    {
        $request->validate(['file' => 'required|file|max:' . self::MAX_KB]);

        $file = $request->file('file');
        $raw = @file_get_contents($file->getRealPath());
        $image = $raw === false ? false : @imagecreatefromstring($raw);

        // GD cannot open an animated webp: its first frame is cut out of the RIFF container as a plain webp. GD may still
        // refuse that (its webp decoder is stricter than ffmpeg), so ffmpeg gets the cut frame, then the file itself.
        if ($image === false && $raw !== false) {
            $still = $this->webpFirstFrame($raw);
            if ($still !== null) {
                $image = @imagecreatefromstring($still) ?: $this->firstFrame($still);
            }
        }

        if ($image === false && $raw !== false) {
            $image = $this->firstFrame($raw);
        }

        if ($image === false) {
            return $this->page('File itu tidak bisa dibuka sebagai gambar. Coba simpan ulang sebagai png atau jpg, lalu unggah lagi.')->setStatusCode(422);
        }

        $width = imagesx($image);
        $height = imagesy($image);

        // a picture bigger than the screens the app draws on is shrunk: a 4 MB webp would otherwise become a 20 MB svga
        $cap = 1080;
        if ($width > $cap || $height > $cap) {
            $scale = min($cap / max($width, 1), $cap / max($height, 1));
            $small = imagescale($image, max(1, (int) round($width * $scale)), max(1, (int) round($height * $scale)));
            if ($small !== false) {
                imagedestroy($image);
                $image = $small;
                $width = imagesx($image);
                $height = imagesy($image);
            }
        }

        ob_start();
        imagepng($image);
        $png = (string) ob_get_clean();
        imagedestroy($image);

        $name = 'gambar-' . $width . 'x' . $height . '-' . date('His') . '.svga';

        return response($this->build($png, $width, $height), 200, [
            'Content-Type' => 'application/octet-stream',
            'Content-Disposition' => 'attachment; filename="' . $name . '"',
        ]);
    }

    /**
     * An animated webp is RIFF/WEBP with a VP8X header, an ANIM chunk and ANMF chunks, one per frame. Each ANMF holds a 16 byte
     * frame header and then the frame's own VP8 / VP8L bitstream (maybe after an ALPH chunk). The first one becomes a still webp:
     * 'RIFF' size 'WEBP' + that bitstream. Returns null for a file that is not an animated webp or cannot be cut.
     */
    private function webpFirstFrame(string $data): ?string
    {
        if (strlen($data) < 30 || substr($data, 0, 4) !== 'RIFF' || substr($data, 8, 4) !== 'WEBP') {
            return null;
        }

        $pos = 12;
        $length = strlen($data);
        $canvasW = 0;
        $canvasH = 0;

        while ($pos + 8 <= $length) {
            $tag = substr($data, $pos, 4);
            $size = unpack('V', substr($data, $pos + 4, 4))[1];
            $body = $pos + 8;

            if ($tag === 'VP8X' && $size >= 10) {
                $canvasW = (ord($data[$body + 4]) | (ord($data[$body + 5]) << 8) | (ord($data[$body + 6]) << 16)) + 1;
                $canvasH = (ord($data[$body + 7]) | (ord($data[$body + 8]) << 8) | (ord($data[$body + 9]) << 16)) + 1;
            }

            if ($tag === 'ANMF' && $size > 16) {
                $inner = substr($data, $body + 16, $size - 16);

                return $this->riffWebp($inner, $canvasW, $canvasH);
            }

            $pos = $body + $size + ($size & 1);
        }

        return null;
    }

    /** 'RIFF' + 'WEBP' around the chunks of one frame (ALPH / VP8 / VP8L), with a VP8X header when the frame has alpha. */
    private function riffWebp(string $chunks, int $width, int $height): string
    {
        $hasAlpha = str_contains(substr($chunks, 0, 4), 'ALPH') || substr($chunks, 0, 4) === 'VP8L';
        $head = '';

        if ($hasAlpha && $width > 0 && $height > 0) {
            $flags = chr(0x10) . "\0\0\0";
            $w = substr(pack('V', $width - 1), 0, 3);
            $h = substr(pack('V', $height - 1), 0, 3);
            $head = 'VP8X' . pack('V', 10) . $flags . $w . $h;
        }

        $payload = 'WEBP' . $head . $chunks;

        return 'RIFF' . pack('V', strlen($payload)) . $payload;
    }

    /** The first frame of any picture or animation ffmpeg can open (bytes in, GD image out); false when it cannot be read. */
    private function firstFrame(string $data)
    {
        $input = tempnam(sys_get_temp_dir(), 'svi');
        file_put_contents($input, $data);
        $image = $this->firstFrameOf($input);
        @unlink($input);

        return $image;
    }

    /** The first frame of the file at $path, as a GD image; false when ffmpeg cannot read it. */
    private function firstFrameOf(string $path)
    {
        $ffmpeg = trim((string) @shell_exec('command -v ffmpeg 2>/dev/null'));
        if ($ffmpeg === '') {
            return false;
        }

        $out = tempnam(sys_get_temp_dir(), 'svf') . '.png';
        @shell_exec(escapeshellcmd($ffmpeg) . ' -y -v error -i ' . escapeshellarg($path) . ' -frames:v 1 ' . escapeshellarg($out) . ' 2>&1');

        $png = is_file($out) ? @file_get_contents($out) : false;
        @unlink($out);

        return $png === false || $png === '' ? false : @imagecreatefromstring($png);
    }

    /**
     * The .svga bytes, exactly as the format is: a zlib-compressed protobuf MovieEntity, not a zip.
     * 1 version, 2 params (viewBoxWidth, viewBoxHeight, fps, frames), 3 images (key -> bytes), 4 sprites.
     * Without the params a player has no canvas size and draws nothing.
     */
    private function build(string $png, int $width, int $height): string
    {
        $key = 'img_0';

        $params = $this->float(1, (float) $width) . $this->float(2, (float) $height)
            . $this->number(3, 15) . $this->number(4, 1);

        $layout = $this->float(1, 0.0) . $this->float(2, 0.0) . $this->float(3, (float) $width) . $this->float(4, (float) $height);
        $transform = $this->float(1, 1.0) . $this->float(2, 0.0) . $this->float(3, 0.0)
            . $this->float(4, 1.0) . $this->float(5, 0.0) . $this->float(6, 0.0);
        $frame = $this->float(1, 1.0) . $this->bytes(2, $layout) . $this->bytes(3, $transform);
        $sprite = $this->string(1, $key) . $this->bytes(2, $frame);

        $movie = $this->string(1, '2.1.0')
            . $this->bytes(2, $params)
            . $this->bytes(3, $this->string(1, $key) . $this->bytes(2, $png))
            . $this->bytes(4, $sprite);

        return (string) gzcompress($movie, 9);
    }

    /** A varint field (wire type 0). */
    private function number(int $field, int $value): string
    {
        return $this->varint($field << 3) . $this->varint($value);
    }

    private function varint(int $value): string
    {
        $out = '';
        while ($value > 0x7F) {
            $out .= chr(($value & 0x7F) | 0x80);
            $value >>= 7;
        }

        return $out . chr($value);
    }

    private function string(int $field, string $value): string
    {
        return $this->varint(($field << 3) | 2) . $this->varint(strlen($value)) . $value;
    }

    private function bytes(int $field, string $value): string
    {
        return $this->string($field, $value);
    }

    private function float(int $field, float $value): string
    {
        return $this->varint(($field << 3) | 5) . pack('g', $value);
    }

    private function page(?string $error = null): Response
    {
        $token = csrf_token();
        $note = $error === null ? '' : '<p class="err">' . e($error) . '</p>';

        $html = <<<HTML
<!doctype html>
<html lang="id"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Konversi ke SVGA</title>
<style>
*{box-sizing:border-box}body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;
font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif;background:#0f1115;color:#e9edf2;padding:20px}
.card{width:100%;max-width:460px;background:#171a21;border:1px solid #262b35;border-radius:18px;padding:22px}
h1{margin:0 0 6px;font-size:20px}p.sub{margin:0 0 18px;color:#9aa4b2;font-size:13px;line-height:1.5}
label.drop{display:block;border:1.5px dashed #39404d;border-radius:14px;padding:26px 14px;text-align:center;color:#9aa4b2;
font-size:13px;cursor:pointer;background:#12151b}
label.drop:hover{border-color:#3d7dff;color:#cfd8e3}
input[type=file]{display:none}
.file{margin:12px 0 0;font-size:13px;color:#cfd8e3;word-break:break-all}
button{width:100%;margin-top:16px;padding:13px;border:0;border-radius:12px;background:#2f7dff;color:#fff;font-size:15px;font-weight:600}
button:disabled{opacity:.5}
.err{margin:0 0 14px;padding:10px 12px;border-radius:10px;background:#3a1d22;color:#ffb4bd;font-size:13px}
p.tip{margin:16px 0 0;font-size:12px;color:#7d8794;line-height:1.5}
</style></head><body>
<form class="card" method="post" action="/svga" enctype="multipart/form-data">
<h1>Konversi gambar ke SVGA</h1>
<p class="sub">Pilih png, jpg, webp, atau gif. Hasilnya file .svga siap diunduh dan dipakai di aplikasi.</p>
{$note}
<input type="hidden" name="_token" value="{$token}">
<label class="drop" for="f">Ketuk untuk memilih gambar<br><span style="font-size:12px">atau seret file ke sini</span></label>
<input id="f" type="file" name="file" accept="image/png,image/jpeg,image/webp,image/gif,image/bmp" required>
<div class="file" id="n"></div>
<button type="submit">Konversi dan unduh</button>
<p class="tip">Gif animasi diambil frame pertamanya. Untuk animasi penuh, ekspor dari After Effects atau Animate CC. Maksimal 10 MB.</p>
</form>
<p class="tip" id="st" style="display:none"></p>
<script>
var form=document.querySelector('form'),f=document.getElementById('f'),n=document.getElementById('n'),
    st=document.getElementById('st'),btn=document.querySelector('button');
f.addEventListener('change',function(){n.textContent=f.files[0]?f.files[0].name+' · '+(f.files[0].size/1048576).toFixed(2)+' MB':'';});
form.addEventListener('submit',function(ev){
  ev.preventDefault();
  if(!f.files[0]){ st.style.display='block'; st.textContent='Pilih gambarnya dulu.'; return; }
  var data=new FormData(form), xhr=new XMLHttpRequest();
  btn.disabled=true; st.style.display='block'; st.textContent='Mengunggah 0%...';
  xhr.open('POST', form.action, true);
  xhr.responseType='blob';
  xhr.upload.onprogress=function(e){
    if(e.lengthComputable){ st.textContent='Mengunggah '+Math.round(e.loaded/e.total*100)+'%...'; }
  };
  xhr.onload=function(){
    btn.disabled=false;
    var type=xhr.getResponseHeader('Content-Type')||'';
    if(xhr.status===200 && type.indexOf('octet-stream')!==-1){
      st.textContent='Selesai. File .svga sedang diunduh.';
      var a=document.createElement('a');
      a.href=URL.createObjectURL(xhr.response);
      a.download='hasil.svga';
      document.body.appendChild(a); a.click(); a.remove();
      setTimeout(function(){URL.revokeObjectURL(a.href);},4000);
    } else {
      var msg='Gagal: server menjawab '+xhr.status+'.';
      if(xhr.status===422){ msg='File itu tidak bisa dibuka sebagai gambar. Coba simpan ulang sebagai png atau jpg.'; }
      if(xhr.status===413){ msg='File terlalu besar. Maksimal 10 MB.'; }
      st.textContent=msg;
    }
  };
  xhr.onerror=function(){ btn.disabled=false; st.textContent='Koneksi terputus saat mengunggah. Coba lagi.'; };
  xhr.send(data);
});
</script></body></html>
HTML;

        return response($html)->header('Content-Type', 'text/html; charset=utf-8');
    }
}
