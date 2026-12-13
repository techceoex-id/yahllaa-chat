#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan tinker --execute='
$u=\App\Models\User::find(1);
\Modules\Vip\Services\VipService::forget(1);
echo "A_ncolor_awal=".json_encode(\App\Support\IdentityAttributes::snapshot(1)["ncolor"] ?? null)."\n";
\Modules\Vip\Services\VipService::setSwitch($u,18,false);
\Modules\Vip\Services\VipService::forget(1);
echo "B_ncolor_saklar_mati=".json_encode(\App\Support\IdentityAttributes::snapshot(1)["ncolor"] ?? null)."\n";
\Modules\Vip\Services\VipService::setSwitch($u,18,true);
\Modules\Vip\Services\VipService::forget(1);
echo "C_ncolor_saklar_hidup=".json_encode(\App\Support\IdentityAttributes::snapshot(1)["ncolor"] ?? null)."\n";
' 2>&1 | grep -E "^[A-C]_" | cut -c1-240
echo "DIAG_SELESAI"
