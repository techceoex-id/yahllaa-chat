#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== semua modul =="
docker exec $C php artisan module:list 2>&1 | grep -E "\[Enabled\]|\[Disabled\]" | wc -l
docker exec $C php artisan module:list 2>&1 | grep "\[Disabled\]"
echo "== endpoint =="
for p in rooms v2/special-ids v1/vip v2/vip; do docker exec $C sh -c "curl -s -o /dev/null -w '$p %{http_code}\n' http://127.0.0.1:8000/api/$p"; done
echo "== terjemahan id cantik di server =="
docker exec $C sh -lc 'grep -l "ID Cantik" /app/Modules/Mall/Resources/lang/*.json 2>/dev/null | wc -l'
