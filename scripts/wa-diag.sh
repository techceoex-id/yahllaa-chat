#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1; D=/app
docker exec $C cat /app/routes/minigame_wallet.php > /tmp/mg.php
cp /tmp/mg.php /tmp/mg.bak
sed -i "s|Route::prefix('api/mini-game')->group(function () {|Route::prefix('api/mini-game')->middleware('throttle:1200,1')->withoutMiddleware('throttle:api')->group(function () {|" /tmp/mg.php
echo "baris hasil:"; grep -n "api/mini-game" /tmp/mg.php | head -3
docker cp /tmp/mg.php $C:/app/routes/minigame_wallet.php
docker exec -w $D $C php -l /app/routes/minigame_wallet.php 2>&1 | tail -1
docker exec -w $D $C php artisan route:clear >/dev/null 2>&1
docker exec -w $D $C php artisan octane:reload 2>&1 | tail -1
echo "== middleware rute =="
docker exec -w $D $C php artisan route:list 2>/dev/null | grep "crazyfruit/wave/game/cfPola" | cut -c1-180
echo "== uji 150 request =="
n429=0
for i in $(seq 1 150); do
  code=$(curl -s -o /dev/null -w "%{http_code}" -m 8 "http://127.0.0.1:8000/api/mini-game/crazyfruit/wave/game/cfPola")
  [ "$code" = "429" ] && n429=$((n429+1))
done
echo "429 dari 150 = $n429"
