#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1; D=/app
echo "== kurva runtime =="
docker exec -w $D $C php artisan tinker --execute="\$c=\Modules\LuckyCashback\Support\LuckyCashbackSettings::curve(); \$ch=\$c->chances(); echo json_encode(['n'=>count(\$ch),'sum'=>round(array_sum(\$ch),4),'p100'=>\$c->pick(100),'p3000'=>\$c->pick(3000),'p8000'=>\$c->pick(8000),'aff'=>\$c->affordable(3,10000,117497819659)]);" 2>&1 | tail -2
echo "== ronde sesudah 05:00 =="
docker exec -w $D $C php artisan tinker --execute="foreach(\DB::table('f_lucky_cashback__rounds')->where('created_at','>','2026-12-15 05:00:00')->orderByDesc('id')->limit(4)->get() as \$r){ echo \$r->id.' mult='.\$r->multiplier.' win='.\$r->win.' base='.\$r->base_win.' at='.\$r->created_at.PHP_EOL; }" 2>&1 | tail -5
