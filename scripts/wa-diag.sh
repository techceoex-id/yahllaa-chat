#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== grep banner =="
docker exec $C sh -lc "grep -rn 'banner' /app/Modules/LuckyCashback --include=*.php | grep -v vendor | cut -c1-180 | head -30"
echo "== berkas modul =="
docker exec $C sh -lc "find /app/Modules/LuckyCashback -name '*.php' | head -30"
