#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1; D=/app
echo "== konstruktor curve =="
docker exec $C sh -lc "sed -n '25,50p' /app/Modules/LuckyCashback/Support/CashbackCurve.php | cut -c1-140" 2>&1
echo "== uji chances =="
docker exec -w $D $C php artisan tinker --execute="\$t=settings()->get('lucky_cashback_tiers'); \$tiers=is_array(\$t)?\$t:(array)json_decode((string)\$t,true); \$c=new \Modules\LuckyCashback\Support\CashbackCurve(\$tiers, (int)settings()->get('lucky_cashback_tilt'), (int)settings()->get('lucky_cashback_return_percent')); echo json_encode(['sum'=>array_sum(\$c->chances()),'pick0'=>\$c->pick(0),'pick5000'=>\$c->pick(5000),'aff3'=>\$c->affordable(3,10000,117497819659)]);" 2>&1 | tail -3
