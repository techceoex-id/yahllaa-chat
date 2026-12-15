#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== sign Mall =="
timeout 180 docker exec -e FEATURE_LOCAL_SIGNING_KEY=/var/local/keys/local-signing.key "$C" php artisan feature:catalogue mall --sign-local 2>&1 | tail -6
timeout 120 docker exec "$C" php artisan feature:cache --no-interaction < /dev/null 2>&1 | tail -3
echo "== module:list =="
docker exec $C php artisan module:list 2>/dev/null | grep -E "Disabled|Enabled" | head -8
timeout 90 docker exec "$C" php artisan octane:reload < /dev/null >/dev/null 2>&1 || true
echo "== api special ids =="
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
foreach (DB::table("special_id_wares")->get() as $w) echo $w->value." warna=".$w->color." tinggi=".$w->capsule_height." angka=".$w->number_size." kilau=".$w->shine_style."\n";
' 2>&1 | tail -4
