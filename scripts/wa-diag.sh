#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
docker exec $C php artisan tinker --execute='
$u = App\Models\User::query()->find(1);
foreach (["mini_user","user_v2","show_user","my_data","profile_rooms","short_user","search_user"] as $s) {
  try { $e = App\Support\UserPayload::extras(null, $s, $u); $has = array_key_exists("special_id", $e); echo $s." => ".($has ? "ADA ".json_encode($e["special_id"]["value"] ?? null) : "tidak ada")."\n"; }
  catch (\Throwable $t) { echo $s." => error ".substr($t->getMessage(),0,60)."\n"; }
}
' 2>&1 | tail -10
