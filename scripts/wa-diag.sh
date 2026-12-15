#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1; D=/app
TS=$(date +%s)
echo "== lokasi include rute lucky =="
docker exec $C sh -lc "grep -rn 'lucky.php\|lucky-web.php' /app/app /app/bootstrap 2>/dev/null | head -5"
echo "== listener sebelum =="
docker exec $C sh -lc "grep -n 'SettleLuckyGift' /app/app/Providers/EventServiceProvider.php"
echo "== patch =="
docker exec $C sh -lc "cp -a /app/app/Providers/EventServiceProvider.php /tmp/EventServiceProvider.php.bak-$TS && sed -i '/SettleLuckyGift::class/s|^|// |' /app/app/Providers/EventServiceProvider.php && php -l /app/app/Providers/EventServiceProvider.php"
echo "== listener sesudah =="
docker exec $C sh -lc "grep -n 'SettleLuckyGift' /app/app/Providers/EventServiceProvider.php"
echo "== clear + reload =="
docker exec -w $D $C php artisan config:clear >/dev/null 2>&1; docker exec -w $D $C php artisan route:clear >/dev/null 2>&1
docker exec -w $D $C php artisan octane:reload 2>&1 | tail -2
echo "== modul =="
docker exec -w $D $C php artisan module:list 2>&1 | grep -E '^\s+\[' | head -12
echo "== rute lucky sesudah =="
docker exec -w $D $C php artisan route:list 2>/dev/null | grep -c 'api/lucky/'
