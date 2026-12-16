#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== api_prefix =="
docker exec $C php artisan tinker --execute='echo "prefix=".config("app.api_prefix")."\n";' 2>&1 | grep prefix | tail -1
echo "== rute room-countries di konsol =="
docker exec $C php artisan route:list 2>/dev/null | grep -c "room-countries"
docker exec $C php artisan route:list 2>/dev/null | grep "room-countries" | head -3 | cut -c1-140
echo "== jumlah rute rooms =="
docker exec $C php artisan route:list 2>/dev/null | grep -c "rooms"
echo "== uji beberapa prefix =="
for p in /api/v1/rooms/room-countries /api/rooms/room-countries /v1/rooms/room-countries; do
  docker exec $C sh -c "curl -s -o /dev/null -w \"$p=%{http_code}\\n\" http://127.0.0.1:8000$p"
done
