#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1; D=/app
echo "== 6 ronde terakhir =="
docker exec -w $D $C php artisan tinker --execute="foreach(\DB::table('f_lucky_cashback__rounds')->orderByDesc('id')->limit(6)->get() as \$r){ echo \$r->id.' sender='.\$r->sender_id.' mult='.\$r->multiplier.' win='.\$r->win.' base='.\$r->base_win.' at='.\$r->created_at.PHP_EOL; }" 2>&1 | tail -7
echo "== announce room =="
docker exec $C sh -lc "grep -rn 'lucky_cashback.announce' /app --include='*.php' -l 2>/dev/null | head -6"
echo "== v1 vip route =="
docker exec -w $D $C php artisan route:list --path=v1/vip 2>&1 | tail -4
