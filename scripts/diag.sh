#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan tinker --execute='
$u=\App\Models\User::find(1);
foreach (["profile_card","my_look","worn_pack","mini_user","user_search_page","show_user"] as $k) {
  try {
    $v=\App\Support\UserPayload::extras($u,$k,$u);
    $keys=array_keys((array)$v);
    echo "P_$k keys=".implode(",", array_slice($keys,0,14))." | colored_name=".json_encode($v["colored_name"] ?? null)." color_name=".json_encode($v["color_name"] ?? null)." has=".json_encode($v["has_color_name"] ?? null)."\n";
  } catch (\Throwable $e) { echo "P_$k ERR ".substr($e->getMessage(),0,100)."\n"; }
}
' 2>&1 | grep -E "^P_" | cut -c1-300
echo "DIAG_SELESAI"
