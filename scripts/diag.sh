#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan tinker --execute='
foreach (\DB::table("f_vip__privileges")->orderBy("kind")->get(["kind","name","mode","user_switch"]) as $r) echo "K ".$r->kind." | ".$r->name." | ".$r->mode." | switch=".$r->user_switch."\n";
echo "N_name_levels:\n";
foreach (\DB::table("f_vip__wares")->where("item","name")->orderBy("level")->get(["level","value"]) as $r) echo "W level=".$r->level." value=".$r->value."\n";
' 2>&1 | grep -E "^K |^W |^N_" | cut -c1-160
echo "DIAG_SELESAI"
