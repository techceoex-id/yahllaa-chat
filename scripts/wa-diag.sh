#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== shape plate =="
docker exec $C sh -lc "sed -n '60,115p' /app/Modules/SpecialId/Services/SpecialIds.php"
echo "== mine =="
docker exec $C sh -lc "sed -n '214,236p' /app/Modules/SpecialId/Services/SpecialIds.php"
echo "== purchase =="
docker exec $C sh -lc "grep -n 'message\|function' /app/Modules/SpecialId/Services/SpecialIdPurchase.php | head -20"
