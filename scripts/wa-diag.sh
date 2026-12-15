#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1; D=/app
echo "== module:list =="
docker exec -w $D $C php artisan module:list 2>&1 | tail -22
echo "== folder lucky lama =="
docker exec $C sh -lc "ls -1 /app/app/Lucky 2>/dev/null | head -5; grep -ril 'luckygift' /app/routes /app/app/Http 2>/dev/null | head -10"
echo "== route lucky =="
docker exec -w $D $C php artisan route:list 2>/dev/null | grep -i lucky | head -12
