#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== semua modul =="
docker exec $C php artisan module:list 2>/dev/null | grep -E "Enabled|Disabled" | head -30
echo "== routes rooms =="
docker exec $C php artisan route:list 2>/dev/null | grep -ciE "rooms"
echo "== api rooms =="
docker exec $C sh -c 'curl -s -o /dev/null -w "rooms %{http_code}\n" http://127.0.0.1:8000/api/rooms'
docker exec $C sh -c 'curl -s http://127.0.0.1:8000/api/rooms | head -c 300; echo'
echo "== feature cache =="
docker exec $C php artisan feature:cache 2>&1 | tail -3
