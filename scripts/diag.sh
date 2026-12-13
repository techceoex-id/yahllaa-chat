#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
RAW=$(docker exec "$C" php artisan tinker --execute='$u=\App\Models\User::find(1); echo "TK:".$u->createToken("diag")->plainTextToken;' 2>&1)
TOKEN=$(printf '%s' "$RAW" | grep -o 'TK:[^ ]*' | tail -1 | sed 's/^TK://')
echo "C_tokenlen: ${#TOKEN}"
docker exec "$C" php artisan tinker --execute='
foreach (["rooms","f_voice_rooms__rooms","voice_rooms","rooms_list"] as $t) {
  if (\Illuminate\Support\Facades\Schema::hasTable($t)) { echo "A_tabel: $t = ".\DB::table($t)->count()."\n"; }
}
$cols = \Illuminate\Support\Facades\Schema::getColumnListing("rooms");
echo "B_kolom_rooms: ".implode(",", array_slice($cols,0,12))."\n";
' 2>&1 | grep -E "^[AB]_"
cat > /tmp/chk.php <<'PHP'
<?php
$token=$argv[1]; $base='https://api.yahllaachat.my.id/';
foreach (["api/v2/rooms/"] as $u) {
  $ctx=stream_context_create(['http'=>['method'=>'GET','timeout'=>25,'ignore_errors'=>true,
    'header'=>"Authorization: Bearer $token\r\nAccept: application/json\r\n"]]);
  $b=@file_get_contents($base.$u,false,$ctx);
  if($b===false){echo "C_url: $u -> GAGAL\n";continue;}
  $j=json_decode($b,true);
  $n = isset($j['data']) && is_array($j['data']) ? count($j['data']) : -1;
  echo "C_url: $u len=".strlen($b)." jumlah=".$n." pesan=".substr((string)($j['message']??''),0,60)."\n";
  echo "C_cuplik: ".substr($b,0,160)."\n";
}
PHP
docker cp /tmp/chk.php "$C:/tmp/chk.php" >/dev/null 2>&1
docker exec "$C" php /tmp/chk.php "$TOKEN" 2>&1 | grep -E "^C_"
echo "DIAG_SELESAI"
