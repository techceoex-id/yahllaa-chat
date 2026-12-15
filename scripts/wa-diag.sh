#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1; D=/app
echo "== pulihkan pool =="
docker exec -w $D $C php artisan tinker --execute="\Modules\LuckyCashback\Entities\LuckyCashbackPool::query()->update(['balance'=>117497819659]); echo 'balance='.\Modules\LuckyCashback\Entities\LuckyCashbackPool::query()->value('balance');" 2>&1 | tail -2
echo "== tiers mentah =="
docker exec -w $D $C php artisan tinker --execute="\$t=settings()->get('lucky_cashback_tiers'); echo gettype(\$t).' :: '.substr(is_string(\$t)?\$t:json_encode(\$t),0,120);" 2>&1 | tail -2
echo "== cleanTiers =="
docker exec -w $D $C php artisan tinker --execute="\$t=settings()->get('lucky_cashback_tiers'); echo json_encode(\Modules\LuckyCashback\Support\CashbackCurve::cleanTiers(is_array(\$t)?\$t:(array)json_decode((string)\$t,true)));" 2>&1 | tail -2
