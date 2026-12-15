#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== routes special id =="
docker exec -w /app $C php artisan route:list 2>/dev/null | grep -i "special-id" | head -8
echo "== berkas module =="
docker exec $C sh -lc "find /app/Modules/SpecialId -type f | head -30"
echo "== plate svga di public =="
docker exec $C sh -lc "find /app/public /app/storage -iname '*plate*' -o -iname '*id_lv*' 2>/dev/null | head -15"
echo "== field ware =="
docker exec $C sh -lc "grep -rn 'plate\|image\|svga' /app/Modules/SpecialId/Http/Resources/*.php 2>/dev/null | head -25"
