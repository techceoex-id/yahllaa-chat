#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1; D=/app
echo "== limiter api =="
docker exec $C sh -lc "sed -n '70,100p' /app/app/Providers/RouteServiceProvider.php"
echo "== file fruit =="
docker exec $C sh -lc "grep -ril 'fruit' /app/routes /app/Modules /app/app 2>/dev/null | head -20"
echo "== route mini-game =="
docker exec -w $D $C php artisan route:list 2>/dev/null | grep -iE "minigame|mini-game|fruit|greedy" | head -20
