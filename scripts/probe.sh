#!/bin/sh
php artisan octane:reload >/dev/null 2>&1
echo "A_ada=$(test -f routes/minigame_wallet.php && echo ya || echo tidak)"
echo "B_rute=$(php artisan route:list 2>/dev/null | grep -ci crazyfruit)"
for u in /api/crazyfruit/wave/game/cfPola /api/crazyfruit/wave/game/userInfo; do
  echo "C_cek=$u -> $(curl -s -o /dev/null -w "%{http_code}" "http://127.0.0.1:8000$u")"
done
