#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1; D=/app
echo "== set tilt 100 =="
docker exec -w $D $C php artisan tinker --execute="settings()->set('lucky_cashback_tilt', 100); echo 'tilt='.settings()->get('lucky_cashback_tilt');" 2>&1 | tail -2
echo "== uji setelah tilt 100 =="
docker exec -w $D $C php artisan tinker --execute="\$c=new \Modules\LuckyCashback\Support\CashbackCurve([3=>5,5=>10,10=>20,20=>35,50=>55,100=>25,200=>20,500=>35,1000=>55], 80.0, true, 1.0, 20.0, 7.0, 100); echo json_encode(['sum'=>round(array_sum(\$c->chances()),4),'pick100'=>\$c->pick(100),'pick5000'=>\$c->pick(5000),'aff'=>\$c->affordable(3,10000,117497819659)]);" 2>&1 | tail -2
echo "== reload =="
docker exec -w $D $C php artisan cache:clear 2>&1 | tail -1
docker exec -w $D $C php artisan octane:reload 2>&1 | tail -1
