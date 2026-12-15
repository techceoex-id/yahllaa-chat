#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1; D=/app
echo "== matikan VipCenter, nyalakan Vip =="
docker exec -w $D $C php artisan module:disable VipCenter 2>&1 | tail -1
docker exec -w $D $C php artisan module:enable Vip 2>&1 | tail -1
echo "== sign vip =="
docker exec -w $D $C sh -lc "grep -o '\"slug\": *\"[a-z_]*\"' /app/Modules/Vip/feature.json"
docker exec -w $D $C sh -lc "FEATURE_LOCAL_SIGNING_KEY=/var/local/keys/local-signing.key php artisan feature:catalogue vip --sign-local" 2>&1 | tail -2
docker exec -w $D $C php artisan feature:clear 2>&1 | tail -1
docker exec -w $D $C php artisan feature:cache 2>&1 | tail -1
docker exec -w $D $C php artisan cache:clear 2>&1 | tail -1
docker exec -w $D $C php artisan octane:reload 2>&1 | tail -1
echo "== modul =="
docker exec -w $D $C php artisan module:list 2>&1 | grep -E "Vip|Disabled"
echo "== rute =="
docker exec -w $D $C php artisan route:list 2>/dev/null | grep -iE "v1/vip|admin/vip|vip-" | cut -c1-110 | head -14
