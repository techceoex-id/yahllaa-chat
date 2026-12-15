#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1; D=/app
echo "== module.json Vip =="
docker exec $C sh -lc "cat /app/Modules/Vip/module.json 2>/dev/null | head -20"
echo "== module.json VipCenter =="
docker exec $C sh -lc "cat /app/Modules/VipCenter/module.json 2>/dev/null | head -20"
echo "== isi Vip =="
docker exec $C sh -lc "ls /app/Modules/Vip | head -20; echo --; ls /app/Modules/VipCenter | head -20"
echo "== status =="
docker exec $C sh -lc "cat /app/modules_statuses.json | tr ',' '\n' | grep -i vip"
echo "== rute admin vip =="
docker exec -w $D $C php artisan route:list 2>/dev/null | grep -i "admin/vip" | head -8 | cut -c1-120
