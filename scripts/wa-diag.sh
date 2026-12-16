#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
F=/app/app/Http/Controllers/MiniGameWallet2Controller.php
echo "== cfSubmitFlowRun 183-215 =="
docker exec $C sed -n '183,215p' "$F" | cut -c1-180
echo "== gBetRun 380-440 =="
docker exec $C sed -n '380,440p' "$F" | cut -c1-180
echo "== log taruhan greedy =="
docker exec $C sh -c 'tail -12 /app/storage/app/greedy-bets.log 2>/dev/null || echo "(tidak ada file log)"'
