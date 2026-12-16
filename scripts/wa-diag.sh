#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
F=/app/app/Http/Controllers/MiniGameWallet2Controller.php
echo "== gBetRun awal 355-382 =="
docker exec $C sed -n '355,382p' "$F" | cut -c1-180
echo "== log taruhan greedy =="
docker exec $C sh -c 'tail -8 /app/storage/app/greedy-bets.log 2>/dev/null || echo "(tidak ada log)"'
echo "== bridge greedy: batas chip =="
docker exec $C sh -c 'grep -nE "chips|bet|max|limit" /app/public/mini-game/greedy/rezo-bridge.js | cut -c1-170 | head -20'
echo "== route throttle =="
docker exec $C sh -c 'grep -nE "throttle|greedy-wallet|bikini|cfSubmitFlow" /app/routes/minigame_wallet.php | cut -c1-150'
