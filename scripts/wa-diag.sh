#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== pemanggil LuckyGift =="
docker exec $C sh -lc "grep -rn 'LuckyGift' /app/app /app/routes --include='*.php' | grep -v 'app/Lucky/' | head -20"
echo "== include rute lucky =="
docker exec $C sh -lc "grep -rn 'lucky' /app/app/Providers/RouteServiceProvider.php /app/bootstrap/app.php 2>/dev/null | head -10"
