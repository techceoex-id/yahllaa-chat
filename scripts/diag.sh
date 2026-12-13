#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan feature:clear >/dev/null 2>&1
echo "A_cache=$(docker exec "$C" php artisan feature:cache 2>&1 | tail -2 | tr "\n" "|" | cut -c1-220)"
docker exec "$C" php artisan cache:clear >/dev/null 2>&1
docker exec "$C" php artisan config:clear >/dev/null 2>&1
echo "B_route_vr=$(docker exec "$C" php artisan route:list --json 2>/dev/null | grep -c "VoiceRooms")"
echo "C_route_mall=$(docker exec "$C" php artisan route:list --json 2>/dev/null | grep -c "Mall")"
RAW=$(docker exec "$C" php artisan tinker --execute='$u=\App\Models\User::find(1); echo "TK:".$u->createToken("diag")->plainTextToken;' 2>&1)
TOKEN=$(printf '%s' "$RAW" | grep -o 'TK:[^ ]*' | tail -1 | sed 's/^TK://')
cat > /tmp/chk.php <<'PHP'
<?php
$token=$argv[1];
$ctx=stream_context_create(['http'=>['method'=>'GET','timeout'=>25,'ignore_errors'=>true,
  'header'=>"Authorization: Bearer $token\r\nAccept: application/json\r\n"]]);
$b=@file_get_contents('https://api.yahllaachat.my.id/api/profile/get/1',false,$ctx);
echo "D_profil_cn=".substr_count($b,'"colored_name"')." frame=".substr_count($b,'"frame"')."\n";
if(preg_match('/"colored_name"\s*:\s*"([^"]*)"/',$b,$m)) echo "E_warna: ".substr($m[1],0,60)."\n";
$ctx2=stream_context_create(['http'=>['method'=>'GET','timeout'=>25,'ignore_errors'=>true,
  'header'=>"Authorization: Bearer $token\r\nAccept: application/json\r\n"]]);
$r=@file_get_contents('https://api.yahllaachat.my.id/api/rooms',false,$ctx2);
$j=json_decode($r,true);
echo "F_rooms: len=".strlen($r)." data=".(isset($j['data'])&&is_array($j['data'])?count($j['data']):-1)." pesan=".substr((string)($j['message']??''),0,40)."\n";
PHP
docker cp /tmp/chk.php "$C:/tmp/chk.php" >/dev/null 2>&1
docker exec "$C" php /tmp/chk.php "$TOKEN" 2>&1 | grep -E "^[DEF]_" | cut -c1-220
echo "DIAG_SELESAI"
