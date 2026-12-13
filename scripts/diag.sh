#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan tinker --execute='
foreach (\DB::table("f_vip__privileges")->orderBy("level")->orderBy("kind")->get(["level","kind","name","mode","user_switch"]) as $p)
  echo "A_priv L".$p->level." kind=".$p->kind." ".$p->name." mode=".$p->mode." sw=".$p->user_switch."\n";
' 2>&1 | grep -E "^A_priv" | cut -c1-160
echo "DIAG_SELESAI"
