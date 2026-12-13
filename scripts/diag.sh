#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
echo "A_patch=$(docker exec "$C" sh -c 'grep -c "user_v1" /app/Modules/Vip/Providers/VipServiceProvider.php')"
RAW=$(docker exec "$C" php artisan tinker --execute='$u=\App\Models\User::find(1); echo "TK:".$u->createToken("diag")->plainTextToken;' 2>&1)
TOKEN=$(printf '%s' "$RAW" | grep -o 'TK:[^ ]*' | tail -1 | sed 's/^TK://')
cat > /tmp/chk.php <<'PHP'
<?php
$token=$argv[1];
$ctx=stream_context_create(['http'=>['method'=>'GET','timeout'=>25,'ignore_errors'=>true,
  'header'=>"Authorization: Bearer $token\r\nAccept: application/json\r\n"]]);
$b=@file_get_contents('https://api.yahllaachat.my.id/api/profile/get/1',false,$ctx);
$j=json_decode($b,true); $d=$j['data']??[];
echo "B_colored=".substr_count($b,'"colored_name"')." has=".substr_count($b,'"has_color_name"')."\n";
if(preg_match('/"colored_name"\s*:\s*"([^"]*)"/',$b,$m)) echo "C_warna: ".substr($m[1],0,60)."\n";
PHP
docker cp /tmp/chk.php "$C:/tmp/chk.php" >/dev/null 2>&1
docker exec "$C" php /tmp/chk.php "$TOKEN" 2>&1 | grep -E "^[BC]_" | cut -c1-200
echo "DIAG_SELESAI"
