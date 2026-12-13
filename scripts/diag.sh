#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
RAW=$(docker exec "$C" php artisan tinker --execute='$u=\App\Models\User::find(1); echo "TK:".$u->createToken("diag")->plainTextToken;' 2>&1)
TOKEN=$(printf '%s' "$RAW" | grep -o 'TK:[^ ]*' | tail -1 | sed 's/^TK://')
cat > /tmp/chk.php <<'PHP'
<?php
$token=$argv[1]; $b0='https://api.yahllaachat.my.id/';
foreach (["api/profile/get/1","api/rooms/","api/rooms"] as $u) {
  $ctx=stream_context_create(['http'=>['method'=>'GET','timeout'=>25,'ignore_errors'=>true,
    'header'=>"Authorization: Bearer $token\r\nAccept: application/json\r\n"]]);
  $b=@file_get_contents($b0.$u,false,$ctx);
  if($b===false){echo "C_url: $u -> GAGAL\n";continue;}
  $j=json_decode($b,true);
  $n = isset($j['data']) && is_array($j['data']) ? count($j['data']) : -1;
  echo "C_url: $u len=".strlen($b)." data=".$n." colored_name=".substr_count($b,'"colored_name"')." pesan=".substr((string)($j['message']??''),0,40)."\n";
  if(preg_match('/"colored_name"\s*:\s*"([^"]*)"/',$b,$m)) echo "C_warna: ".substr($m[1],0,50)."\n";
}
PHP
docker cp /tmp/chk.php "$C:/tmp/chk.php" >/dev/null 2>&1
docker exec "$C" php /tmp/chk.php "$TOKEN" 2>&1 | grep -E "^C_"
echo "DIAG_SELESAI"
