#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== undian =="
docker exec $C sh -lc "sed -n '118,140p' /app/Modules/LuckyCashback/Services/LuckyCashbackRoundService.php | cut -c1-150" 2>&1
echo "== pick =="
docker exec $C sh -lc "sed -n '158,178p' /app/Modules/LuckyCashback/Support/CashbackCurve.php | cut -c1-150" 2>&1
