#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1; D=/app
echo "== payload builder =="
docker exec $C sh -lc "sed -n '205,246p' /app/Modules/LuckyCashback/Services/LuckyCashbackRoundService.php | cut -c1-120" 2>&1
echo "== ronde terakhir =="
docker exec -w $D $C php artisan tinker --execute="\$r=\DB::table('f_lucky_cashback__rounds')->orderByDesc('id')->first(); echo json_encode(\$r);" 2>&1 | tail -3
echo "== setting banner =="
docker exec -w $D $C php artisan tinker --execute="echo json_encode([settings()->get('lucky_cashback_banner_min_multiplier'), settings()->get('lucky_cashback_banner_min_win')]);" 2>&1 | tail -2
