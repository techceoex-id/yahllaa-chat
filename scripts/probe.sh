#!/bin/sh
php artisan octane:reload >/dev/null 2>&1
echo "A_web=$(grep -c minigame_wallet routes/web.php)"
echo "B_rute=$(php artisan route:list 2>/dev/null | grep -ci crazyfruit)"
for u in /crazyfruit/wave/game/cfPola /crazyfruit/wave/game/userInfo /api/crazyfruit/wave/game/cfPola; do
  echo "C_cek=$u -> $(curl -s -o /dev/null -w "%{http_code}" "http://127.0.0.1:8000$u")"
done
