#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan tinker --execute='
foreach (\DB::table("f_vip__bag")->orderBy("user_id")->orderBy("level")->get(["id","user_id","level","is_worn","expires_at","switches"]) as $r)
  echo "A_bag ".json_encode($r)."\n";
foreach (\DB::table("users")->whereIn("id", \DB::table("f_vip__bag")->pluck("user_id")->unique())->get(["id","name"]) as $u)
  echo "B_user ".$u->id." ".$u->name."\n";
' 2>&1 | grep -E "^[AB]_" | cut -c1-260
echo "DIAG_SELESAI"
