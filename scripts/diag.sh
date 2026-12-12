#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan tinker --execute='
$u=\App\Models\User::find(1);
\Modules\Vip\Services\VipService::forget(1);
echo "A_vip_level=".(int)\Modules\Vip\Services\VipService::active(1)["level"]."\n";
echo "B_privilegeHas18=".json_encode(\Modules\Vip\Services\VipService::privilegeHas($u,18))."\n";
echo "C_privilegeColor=".json_encode(\Modules\Vip\Services\VipService::privilegeColor($u))."\n";
echo "D_getColorName=".json_encode(\Modules\Mall\Support\UserPackHelper::getColorName($u))."\n";
$b=\DB::table("f_vip__bag")->where("user_id",1)->get(["level","is_worn","switches"]);
foreach($b as $r) echo "E_bag=".json_encode($r)."\n";
' 2>&1 | grep -E "^[A-E]_" 
echo "DIAG_SELESAI"
