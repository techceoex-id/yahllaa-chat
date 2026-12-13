#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
RAW=$(docker exec "$C" php artisan tinker --execute='$u=\App\Models\User::find(1); if(!$u){echo "NOUSER";exit;} echo "TK:".$u->createToken("diag")->plainTextToken;' 2>&1)
echo "C_raw: $(printf '%s' "$RAW" | tr -d '\r' | tail -2 | cut -c1-120)"
TOKEN=$(printf '%s' "$RAW" | grep -o 'TK:[^ ]*' | tail -1 | sed 's/^TK://')
echo "C_tokenlen: ${#TOKEN}"
if [ -n "$TOKEN" ]; then
  cat > /tmp/chk.php <<'PHP'
<?php
$token=$argv[1];
foreach (["api/v2/profile/get/1","api/v2/moments/feed","api/v2/profile/visitors"] as $u) {
  $ctx=stream_context_create(['http'=>['method'=>'GET','timeout'=>20,'ignore_errors'=>true,
    'header'=>"Authorization: Bearer $token\r\nAccept: application/json\r\n"]]);
  $b=@file_get_contents("http://127.0.0.1/$u",false,$ctx);
  if($b===false){echo "C_url: $u -> GAGAL\n";continue;}
  echo "C_url: $u len=".strlen($b)." colored_name=".substr_count($b,'"colored_name"')." color_name=".substr_count($b,'"color_name"')."\n";
  if(preg_match('/"colored_name"\s*:\s*"([^"]*)"/',$b,$m)) echo "C_contoh: ".substr($m[1],0,50)."\n";
}
PHP
  docker cp /tmp/chk.php "$C:/tmp/chk.php" >/dev/null 2>&1
  docker exec "$C" php /tmp/chk.php "$TOKEN" 2>&1 | grep -E "^C_"
fi
echo "DIAG_SELESAI"
