<?php

namespace App\Http\Controllers\Admin;

use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

/**
 * Pengumuman resmi: menulis baris official_messages dari panel.
 * user_id = 0 berarti semua user; user_id tertentu berarti satu orang.
 * Bagian dari aplikasi, bukan modul rilis, jadi tidak perlu re-sign dan tidak butuh build APK.
 */
class OfficialMessagePanelController
{
    private const KIND = 'official.announcement';

    public function index(Request $request)
    {
        $msg = (string) $request->query('msg', '');
        $err = (string) $request->query('err', '');
        $csrf = csrf_token();
        $base = url(config('admin.route.prefix') . '/pesan-resmi');

        $rows = DB::table('official_messages as m')
            ->leftJoin('official_message_reads as r', 'r.official_message_id', '=', 'm.id')
            ->where('m.kind', self::KIND)
            ->groupBy('m.id', 'm.title', 'm.user_id', 'm.created_at')
            ->orderByDesc('m.id')
            ->limit(20)
            ->get(['m.id', 'm.title', 'm.user_id', 'm.created_at', DB::raw('COUNT(r.id) as pembaca')]);

        $list = '';
        foreach ($rows as $r) {
            $target = ((int) $r->user_id) === 0 ? 'Semua user' : ('User #' . (int) $r->user_id);
            $list .= '<tr><td>' . (int) $r->id . '</td><td>' . htmlspecialchars((string) $r->title)
                . '</td><td>' . $target . '</td><td>' . (int) $r->pembaca . '</td><td>'
                . htmlspecialchars((string) $r->created_at) . '</td></tr>';
        }
        if ($list === '') {
            $list = '<tr><td colspan="5" class="muted">Belum ada pengumuman.</td></tr>';
        }

        $flash = '';
        if ($msg !== '') { $flash .= '<div class="ok">' . htmlspecialchars($msg) . '</div>'; }
        if ($err !== '') { $flash .= '<div class="err">' . htmlspecialchars($err) . '</div>'; }

        $html = <<<HTML
<!doctype html><html lang="id"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Pesan Resmi</title>
<style>
body{font:15px/1.5 system-ui,sans-serif;background:#f4f6fb;margin:0;padding:24px;color:#1d2433}
.card{max-width:760px;margin:0 auto 18px;background:#fff;border-radius:12px;padding:20px;box-shadow:0 1px 3px rgba(16,24,40,.08)}
h1{font-size:19px;margin:0 0 4px}h2{font-size:15px;margin:0 0 12px}
p.muted{color:#667085;margin:4px 0 14px}
label{display:block;font-weight:600;margin:12px 0 6px}
input[type=text],input[type=number],textarea{width:100%;padding:9px 11px;border:1px solid #d0d5dd;border-radius:8px;font-size:15px;font-family:inherit}
textarea{min-height:110px}
button{margin-top:14px;padding:10px 16px;border:0;border-radius:8px;font-size:15px;font-weight:600;cursor:pointer;background:#175cd3;color:#fff}
table{width:100%;border-collapse:collapse;font-size:14px}
th,td{padding:8px 6px;border-bottom:1px solid #eef1f6;text-align:left}
th{color:#667085;font-weight:600}
.ok{background:#ecfdf3;border:1px solid #abefc6;color:#067647;padding:10px 12px;border-radius:8px;margin-bottom:14px}
.err{background:#fef3f2;border:1px solid #fecdca;color:#b42318;padding:10px 12px;border-radius:8px;margin-bottom:14px}
</style></head><body>
{$flash}
<div class="card">
<h1>Pesan Resmi</h1>
<p class="muted">Pengumuman muncul di kotak notifikasi aplikasi. Isi user 0 untuk semua user, atau isi ID user untuk satu orang.</p>
<form method="post" action="{$base}/send">
<input type="hidden" name="_token" value="{$csrf}">
<label>Judul</label>
<input type="text" name="title" maxlength="180" placeholder="Contoh: Pemeliharaan server malam ini" required>
<label>Isi pengumuman</label>
<textarea name="body" placeholder="Tulis isi pengumuman di sini" required></textarea>
<label>Kirim ke (0 = semua user)</label>
<input type="number" name="user_id" value="0" min="0" step="1">
<button type="submit">Kirim pengumuman</button>
</form>
</div>
<div class="card">
<h2>Pengumuman terakhir</h2>
<table>
<tr><th>ID</th><th>Judul</th><th>Tujuan</th><th>Pembaca</th><th>Dikirim</th></tr>
{$list}
</table>
</div>
</body></html>
HTML;

        return response($html);
    }

    public function send(Request $request)
    {
        $title = trim((string) $request->input('title', ''));
        $body = trim((string) $request->input('body', ''));
        $userId = (int) $request->input('user_id', 0);
        $back = url(config('admin.route.prefix') . '/pesan-resmi');

        if ($title === '' || $body === '') {
            return redirect($back . '?err=' . urlencode('Judul dan isi wajib diisi'));
        }

        DB::table('official_messages')->insert([
            'title' => mb_substr($title, 0, 250),
            'title_ar' => mb_substr($title, 0, 250),
            'user_id' => max(0, $userId),
            'type' => 1,
            'kind' => self::KIND,
            'data' => json_encode([
                'body' => $body,
                'content' => $body,
                'title' => $title,
                'sent_by' => 'panel',
            ], JSON_UNESCAPED_UNICODE),
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        $target = $userId > 0 ? ('user #' . $userId) : 'semua user';

        return redirect($back . '?msg=' . urlencode('Pengumuman terkirim ke ' . $target));
    }
}
