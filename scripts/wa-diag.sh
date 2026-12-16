#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== minigame_wallet.php 70-140 =="
docker exec $C sed -n '70,140p' /app/routes/minigame_wallet.php | cut -c1-200
echo "== throttle:api definisi =="
docker exec $C sed -n '70,84p' /app/app/Providers/RouteServiceProvider.php | cut -c1-200
echo "== bagian cf di rezo-bridge crazyfruit =="
docker exec $C sh -c 'ls /app/public/mini-game/crazyfruit | head -20'
