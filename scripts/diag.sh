#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
docker exec "$C" php artisan tinker --execute='
$u=\App\Models\User::find(1);
$v=\Modules\Vip\Services\VipService::active($u);
echo "A_aktif: ".(is_array($v)?("level=".$v["level"]." worn=".var_export($v["is_worn"],true)):"tidak ada")."\n";
\Modules\Vip\Services\VipService::wear($u,7);
$v2=\Modules\Vip\Services\VipService::active($u);
echo "B_setelah_wear: ".(is_array($v2)?("level=".$v2["level"]." worn=".var_export($v2["is_worn"],true)):"tidak ada")."\n";
echo "C_warna: [".(\Modules\Vip\Services\VipService::privilegeColor($u)??"")."]\n";
echo "D_switch=".(\Modules\Vip\Services\VipService::privilegeHas($u,18)?"on":"off")."\n";
' 2>&1 | grep -E "^[A-D]_" | cut -c1-200
echo "DIAG_SELESAI"
