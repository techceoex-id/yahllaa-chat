#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== cadangkan rute inti =="
docker exec $C sh -lc 'cp /app/routes/api.php /tmp/api.php.before-vip-restore && echo cadangan-ok'
echo "== buang adapter /v1/vip buatan saya dari routes/api.php (tanpa menyentuh modul) =="
docker exec $C php -r '
$p="/app/routes/api.php"; $s=file_get_contents($p);
$start=strpos($s,"// The VIP page the installed app reads (/api/v1/vip).");
if($start!==false){ $s=rtrim(substr($s,0,$start))."\n"; file_put_contents($p,$s); echo "adapter dibuang\n"; } else { echo "adapter tidak ditemukan\n"; }
'
docker exec $C php -l /app/routes/api.php
echo "== ganti modul aktif =="
docker exec $C php artisan module:disable VipCenter 2>&1 | tail -2
docker exec $C php artisan module:enable Vip 2>&1 | tail -2
echo "== cache =="
docker exec $C php artisan route:clear 2>&1 | tail -1
docker exec $C php artisan feature:clear 2>&1 | tail -1
docker exec $C php artisan feature:cache 2>&1 | tail -2
docker exec $C php artisan cache:clear 2>&1 | tail -1
docker exec $C php artisan octane:reload 2>&1 | tail -1
echo "== modul =="
docker exec $C php artisan module:list 2>&1 | grep -E "Vip|Disabled"
echo "== rute v1/vip =="
docker exec $C php artisan route:list 2>&1 | grep -E "v1/vip" | head -10
