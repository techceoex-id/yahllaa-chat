#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
D=/app/public/mini-game/crazyfruit
echo "== bridge fruit: endpoint & field =="
docker exec $C sh -c "grep -nE 'submitFlow|betAmount|winAmount|type|chips|bet' $D/rezo-bridge.js | cut -c1-180 | head -24"
echo "== bundle: pola menang =="
docker exec $C sh -c "grep -oE 'submitFlow|betAmount|winAmount|cfRonde|cfLive|\"type\":[0-9]' $D/assets/*.js | sort | uniq -c | head -12"
echo "== throttle lain di grup =="
docker exec $C sh -c "grep -nE 'Route::(get|post|match).*(greedy|bikini|crazyfruit|settings)' /app/routes/minigame_wallet.php | cut -c1-150"
