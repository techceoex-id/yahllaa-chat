#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1; D=/app
echo "== 5 ronde terakhir =="
docker exec -w $D $C php artisan tinker --execute="foreach(\DB::table('f_lucky_cashback__rounds')->orderByDesc('id')->limit(5)->get() as \$r){ echo \$r->id.' mult='.\$r->multiplier.' win='.\$r->win.' base='.\$r->base_win.' cost='.\$r->cost.PHP_EOL; }" 2>&1 | tail -6
