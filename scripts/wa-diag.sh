#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== blok ronde =="
docker exec $C sh -lc "sed -n '180,235p' /app/Modules/LuckyCashback/Services/LuckyCashbackRoundService.php"
