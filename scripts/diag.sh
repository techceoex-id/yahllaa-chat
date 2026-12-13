#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "A_file=$(docker exec "$C" sh -c 'grep -c "saveDedicated" /app/Modules/Vip/Admin/VipDedicateController.php')"
echo "B_sintaks=$(docker exec "$C" sh -c 'cd /app && php -l Modules/Vip/Admin/VipDedicateController.php' | head -1)"
docker exec "$C" php artisan tinker --execute='
$u=1;
foreach ([1,2] as $i) {
  try { $r=\Modules\Vip\Services\VipService::grant($u,7,30,"admin"); echo "C_kirim".$i.": ok level=".$r->level." sampai=".$r->expires_at."\n"; }
  catch (\Throwable $e) { echo "C_kirim".$i.": GAGAL ".substr($e->getMessage(),0,200)."\n"; }
}
' 2>&1 | grep -E "^C_" | cut -c1-220
echo "DIAG_SELESAI"
