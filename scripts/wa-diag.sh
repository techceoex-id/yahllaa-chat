#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1; D=/app
echo "== routes/minigame_wallet.php =="
docker exec $C sh -lc "sed -n '1,60p' /app/routes/minigame_wallet.php"
echo "== grep batas taruhan di controller =="
docker exec $C sh -lc "grep -rn 'max_bet\|maxBet\|min_bet\|limit\|429\|TooMany' /app/app/Http/Controllers/Api/V1/MiniGameWallet2Controller.php 2>/dev/null | head -25"
echo "== file controller =="
docker exec $C sh -lc "ls -l /app/app/Http/Controllers/Api/V1/MiniGameWallet2Controller.php 2>/dev/null || find /app -name 'MiniGameWallet2Controller.php' 2>/dev/null | head -3"
