#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
echo "A_prefix=$(docker exec "$C" sh -c 'grep -E "^API_PREFIX" /app/.env | head -1')"
docker exec "$C" php artisan route:list --columns=method,uri 2>/dev/null | grep -E "profile/get|v[0-9]/rooms/? |rooms \{" | head -6 | sed 's/^/B_route: /'
RAW=$(docker exec "$C" php artisan tinker --execute='$u=\App\Models\User::find(1); echo "TK:".$u->createToken("diag")->plainTextToken;' 2>&1)
TOKEN=$(printf '%s' "$RAW" | grep -o 'TK:[^ ]*' | tail -1 | sed 's/^TK://')
cat > /tmp/chk.php <<'PHP'
<?php
$token=$argv[1]; $base='https://api.yahllaachat.my.id/';
foreach (["api/v2/profile/get/1","api/v2/rooms/","api/v2/rooms"] as $u) {
  $ctx=stream_context_create(['http'=>['method'=>'GET','timeout'=>25,'ignore_errors'=>true,
    'header'=>"Authorization: Bearer $token\r\nAccept: application/json\r\n"]]);
  $b=@file_get_contents($base.$u,false,$ctx);
  if($b===false){echo "C_url: $u -> GAGAL\n";continue;}
  $j=json_decode($b,true);
  $n = isset($j['data']) && is_array($j['data']) ? count($j['data']) : -1;
  echo "C_url: $u len=".strlen($b)." data=".$n." cn=".substr_count($b,'"colored_name"')." pesan=".substr((string)($j['message']??''),0,40)."\n";
}
PHP
docker cp /tmp/chk.php "$C:/tmp/chk.php" >/dev/null 2>&1
docker exec "$C" php /tmp/chk.php "$TOKEN" 2>&1 | grep -E "^C_"
echo "DIAG_SELESAI"
