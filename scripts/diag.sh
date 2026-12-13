#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
T=$(docker exec "$C" php artisan tinker --execute='$r=\DB::table("f_vip__bag_items")->where("is_worn",1)->where("expires_at",">",now())->orderByDesc("id")->first(); $uid=$r?(int)$r->user_id:1; echo "TK:".$uid.":".\App\Models\User::find($uid)->createToken("diag")->plainTextToken;' 2>&1 | grep -o 'TK:[0-9]*:[^ ]*' | tail -1)
UID_=$(printf '%s' "$T" | cut -d: -f2); TOKEN=$(printf '%s' "$T" | cut -d: -f3)
echo "C_uid: ${UID_:-kosong} tokenlen: ${#TOKEN}"
cat > /tmp/chk.php <<'PHP'
<?php
$token = $argv[1]; $uid = (int) $argv[2];
$urls = ["api/v2/profile/get/$uid", "api/v2/moments/feed", "api/v2/profile/visitors"];
foreach ($urls as $u) {
    $ctx = stream_context_create(['http' => ['method' => 'GET', 'timeout' => 20, 'ignore_errors' => true,
        'header' => "Authorization: Bearer $token\r\nAccept: application/json\r\n"]]);
    $b = @file_get_contents("http://127.0.0.1/$u", false, $ctx);
    if ($b === false) { echo "C_url: $u -> GAGAL\n"; continue; }
    $cn = substr_count($b, '"colored_name"'); $c2 = substr_count($b, '"color_name"');
    echo "C_url: $u len=".strlen($b)." colored_name=$cn color_name=$c2\n";
    if (preg_match('/"colored_name"\s*:\s*"([^"]*)"/', $b, $m)) echo "C_contoh: ".substr($m[1],0,60)."\n";
}
PHP
docker cp /tmp/chk.php "$C:/tmp/chk.php" >/dev/null 2>&1
docker exec "$C" php /tmp/chk.php "$TOKEN" "${UID_:-1}" 2>&1 | grep -E "^C_"
echo "DIAG_SELESAI"
