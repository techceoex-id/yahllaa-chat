#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "A_ps=$(docker ps --format "{{.Names}}" | tr "\n" " ")"
echo "B_nginx=$(grep -rl "crazyfruit" /etc/nginx /opt 2>/dev/null | head -6 | tr "\n" " ")"
echo "C_rute=$(docker exec "$C" sh -c 'sed -n "95,115p" routes/minigame_wallet.php | cut -c1-140' | tr "\n" "|")"
echo "D_http=$(docker exec "$C" sh -c 'for p in "crazyfruit/wave/game/userInfo" "crazyfruit/wave/game/cfPola"; do printf "%s=%s " "$p" "$(curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:8000/api/$p)"; done')"
echo "DIAG_SELESAI"
