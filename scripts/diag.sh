#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" sh -c 'echo "HASIL modul lucky:"; ls /app/Modules | grep -i lucky; echo "--- berkas banner/pecahan ---"; grep -rln "banner\|pecahan\|fraction\|multiple" /app/Modules/LuckyCashback 2>/dev/null | head -8; echo "--- rute api ---"; grep -rn "Route::" /app/Modules/LuckyCashback/Routes/*.php 2>/dev/null | cut -c1-150 | head -12; echo "--- error terakhir ---"; f=$(ls -t storage/logs/laravel*.log | head -1); grep -nE "^\[20[0-9-]+ [0-9:]+\] [a-z]+\.ERROR" "$f" | tail -3 | cut -c1-200'
echo "DIAG_SELESAI"
