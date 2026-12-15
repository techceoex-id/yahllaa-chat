#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1; D=/app
echo "== flag places =="
docker exec -w $D $C php artisan tinker --execute="echo json_encode(array_filter(settings()->all(), fn(\$k)=>str_contains((string)\$k,'places')||str_contains((string)\$k,'games.launch'), ARRAY_FILTER_USE_KEY));" 2>&1 | tail -3
echo "== uji curve 7 arg =="
docker exec -w $D $C php artisan tinker --execute="\$c=new \Modules\LuckyCashback\Support\CashbackCurve([3=>5,5=>10,10=>20,20=>35,50=>55,100=>25,200=>20,500=>35,1000=>55], 80.0, true, 1.0, 20.0, 7.0, 45); echo json_encode(['sum'=>round(array_sum(\$c->chances()),4),'pick0'=>\$c->pick(0),'pick5000'=>\$c->pick(5000),'aff'=>\$c->affordable(3,10000,117497819659)]);" 2>&1 | tail -3
