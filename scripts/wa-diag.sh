#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== berkas =="
docker exec $C sh -lc 'find /app/Modules/LuckyCashback -name "*.php" | grep -iE "round|send|controller|service" | head -20'
echo "== banner/mult =="
docker exec $C sh -lc 'grep -rn "banner\|mult" /app/Modules/LuckyCashback --include=*.php | grep -vE "^.*Test" | head -30'
