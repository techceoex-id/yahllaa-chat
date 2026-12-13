#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan tinker --execute='
$n = \DB::table("f_vip__privileges")->where("kind",30)->where("level","<",7)->delete();
echo "A_dihapus=$n\n";
foreach (\DB::table("f_vip__privileges")->where("kind",30)->orderBy("level")->get(["level","name","mode","user_switch"]) as $r)
  echo "B_sisa L".$r->level." ".$r->name." mode=".$r->mode." sw=".$r->user_switch."\n";
' 2>&1 | grep -E "^[AB]_" | cut -c1-160
echo "DIAG_SELESAI"
