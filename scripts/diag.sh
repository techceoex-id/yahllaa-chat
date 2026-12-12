#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
URL='https://media.base44.com/images/private/6b1961a3ffab4accfbef938d/app-users/6b1961a3ffab4accfbef938e/whatsapp/your_agent/6b1961a3ffab4accfbef938e/7b0699ef36c1eac4140afbef6642535b_frame_1782991162_jiXQlwZdjjA71.webp?token=eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJ1cm46YXBwOjU4OGQ5ZTIzMjViYTQ5Mzk4ZDg0ZjhjNzM0ZGM3OWE5Iiwic3ViIjoidXJuOmFwcDo1ODhkOWUyMzI1YmE0OTM5OGQ4NGY4YzczNGRjNzlhOSIsImF1ZCI6WyJ1cm46c2VydmljZTpmaWxlLmRvd25sb2FkIl0sImlhdCI6MTc5NzA3OTc4OCwiZXhwIjoxNzk3MDgzMzg4LCJqdGkiOiJjNDUwYjhlNy01MjQ0LTRmNjgtYjJmMy0wNTgwNzBlNjBmMTUiLCJvYmoiOltbeyJwYXRoIjoiL3ByaXZhdGUvNmIxOTYxYTNmZmFiNGFjY2ZiZWY5MzhkL2FwcC11c2Vycy82YjE5NjFhM2ZmYWI0YWNjZmJlZjkzOGUvd2hhdHNhcHAveW91cl9hZ2VudC82YjE5NjFhM2ZmYWI0YWNjZmJlZjkzOGUvN2IwNjk5ZWYzNmMxZWFjNDE0MGFmYmVmNjY0MjUzNWJfZnJhbWVfMTc4Mjk5MTE2Ml9qaVhRbHdaZGpqQTcxLndlYnAifV1dfQ.Ui0r3hvhRh3lmoqPMxPjvMsgJ-8E3UPa-2WD2mav2qA'
docker exec "$C" sh -c 'curl -s -o /tmp/their.webp "'"$URL"'"; ls -l /tmp/their.webp | awk "{print \"unduh:\",\$5,\"byte\"}"
cat > /tmp/dbg.php <<"P"
<?php
$d = file_get_contents("/tmp/their.webp");
echo "HASIL debug webp:".PHP_EOL;
echo "  gd baca langsung: ".(@imagecreatefromstring($d) !== false ? "berhasil" : "gagal").PHP_EOL;
echo "  memory_limit: ".ini_get("memory_limit").PHP_EOL;
// potong frame pertama
$pos=12; $len=strlen($d); $W=0; $H=0; $inner=null;
while ($pos+8 <= $len) {
    $tag=substr($d,$pos,4); $size=unpack("V",substr($d,$pos+4,4))[1]; $body=$pos+8;
    if ($tag==="VP8X" && $size>=10) { $W=(ord($d[$body+4])|(ord($d[$body+5])<<8)|(ord($d[$body+6])<<16))+1; $H=(ord($d[$body+7])|(ord($d[$body+8])<<8)|(ord($d[$body+9])<<16))+1; }
    if ($tag==="ANMF" && $size>16) { $inner=substr($d,$body+16,$size-16); break; }
    $pos=$body+$size+($size&1);
}
echo "  kanvas: {$W}x{$H}, isi frame: ".strlen((string)$inner)." byte, awal: ".substr((string)$inner,0,4).PHP_EOL;
$head = "VP8X".pack("V",10).chr(0x10)."\0\0\0".substr(pack("V",$W-1),0,3).substr(pack("V",$H-1),0,3);
$payload = "WEBP".$head.$inner;
$still = "RIFF".pack("V",strlen($payload)).$payload;
echo "  webp diam: ".strlen($still)." byte, gd baca: ".(@imagecreatefromstring($still) !== false ? "berhasil" : "gagal").PHP_EOL;
$t=tempnam(sys_get_temp_dir(),"x").".webp"; file_put_contents($t,$still);
echo "  ffmpeg baca: ".trim((string) shell_exec("ffmpeg -y -v error -i ".escapeshellarg($t)." -frames:v 1 /tmp/f.png 2>&1 | head -2")).(is_file("/tmp/f.png")?" (png terbentuk)":"").PHP_EOL;
P
php /tmp/dbg.php 2>&1 | head -10
grep -c "webpFirstFrame" /app/app/Http/Controllers/Web/SvgaToolController.php'
echo "DIAG_SELESAI"
