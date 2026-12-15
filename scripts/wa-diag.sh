#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== konstruktor =="
docker exec $C sh -lc "sed -n '28,46p' /app/Modules/LuckyCashback/Support/CashbackCurve.php" 2>&1
echo "== pemanggil curve =="
docker exec $C sh -lc "grep -rn 'new CashbackCurve' /app/Modules/LuckyCashback | cut -c1-200" 2>&1
echo "== rollOnce =="
docker exec $C sh -lc "grep -n -A6 'function rollOnce' /app/Modules/LuckyCashback/Services/LuckyCashbackRoundService.php | cut -c1-160" 2>&1
