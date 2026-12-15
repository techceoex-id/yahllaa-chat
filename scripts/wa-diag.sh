#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== akhir chances =="
docker exec $C sh -lc "sed -n '145,178p' /app/Modules/LuckyCashback/Support/CashbackCurve.php | cut -c1-140" 2>&1
echo "== settings curve =="
docker exec $C sh -lc "sed -n '60,90p' /app/Modules/LuckyCashback/Support/LuckyCashbackSettings.php | cut -c1-140" 2>&1
