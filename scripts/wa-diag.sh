#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== api controller =="
docker exec $C sh -lc "sed -n '20,110p' /app/Modules/SpecialId/Http/Controllers/Api/V1/SpecialIdController.php"
echo "== routes api =="
docker exec $C sh -lc "cat /app/Modules/SpecialId/Routes/api.php | head -30"
