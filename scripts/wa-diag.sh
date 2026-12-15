#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== kunci Special ID =="
docker exec $C sh -lc 'grep -l "Special ID" /app/Modules/Mall/Resources/lang/*.json 2>/dev/null | wc -l'
docker exec $C sh -lc 'grep -o "Special ID[^\"]*" /app/Modules/Mall/Resources/lang/en.json | head -3'
echo "== versi modul mall di server =="
docker exec $C sh -lc 'ls -la /app/Modules/Mall/Resources/lang/en.json | awk "{print \$5, \$6, \$7, \$8}"'
