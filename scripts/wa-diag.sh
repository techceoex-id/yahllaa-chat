#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== routes 55-120 =="
docker exec $C sh -lc "sed -n '55,120p' /app/routes/minigame_wallet.php" | cut -c1-220
echo "== ctrl: bet/limit =="
docker exec $C sh -lc "grep -nE 'bet|amount|min|max|throttle|RateLimiter|abort\(' /app/app/Http/Controllers/MiniGameWallet2Controller.php | head -40" | cut -c1-200
