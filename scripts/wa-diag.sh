#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== undian multiplier =="
docker exec $C sh -lc "grep -rn 'multiplier' /app/Modules/LuckyCashback/Services/LuckyCashbackRoundService.php | sed -n '1,20p' | cut -c1-140" 2>&1
echo "== curve =="
docker exec $C sh -lc "ls /app/Modules/LuckyCashback/Support/; grep -rn 'function ' /app/Modules/LuckyCashback/Support/CashbackCurve.php | cut -c1-120" 2>&1
