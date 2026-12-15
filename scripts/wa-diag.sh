#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== BETS bikini =="
docker exec $C sh -lc 'grep -n "BETS" -A3 /app/app/MiniGame/BikiniEngine.php | head -12'
echo "== controller bikini 55-120 =="
docker exec $C sh -lc 'sed -n "55,120p" /app/app/Http/Controllers/MiniGameWalletController.php'
echo "== chips di controller greedy/cf =="
docker exec $C sh -lc 'grep -n "chips" /app/app/Http/Controllers/MiniGameWallet2Controller.php | head -12'
echo "== bet di js bikini =="
docker exec $C sh -lc 'grep -oE ".{60}(chips|betList|betOptions|bets)\b.{60}" /app/public/mini-game/bikini/game.js | head -10'
