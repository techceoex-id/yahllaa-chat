#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1; D=/app
echo "== enable + sign =="
docker exec -w $D $C php artisan module:enable VipCenter 2>&1 | tail -2
docker exec -w $D $C sh -lc "FEATURE_LOCAL_SIGNING_KEY=/var/local/keys/local-signing.key php artisan feature:catalogue vip_center --sign-local" 2>&1 | tail -2
docker exec -w $D $C php artisan feature:clear 2>&1 | tail -1
docker exec -w $D $C php artisan feature:cache 2>&1 | tail -1
docker exec -w $D $C php artisan cache:clear 2>&1 | tail -1
docker exec -w $D $C php artisan octane:reload 2>&1 | tail -1
echo "== modul =="
docker exec -w $D $C php artisan module:list 2>&1 | grep -E "VipCenter|Disabled"
echo "== rute vip =="
docker exec -w $D $C php artisan route:list 2>/dev/null | grep -c "vip"
