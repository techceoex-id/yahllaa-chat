#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan tinker --execute='
foreach (\DB::table("f_vip__bag")->where("user_id",1)->get(["level","is_worn","switches"]) as $r) echo "A_bag ".json_encode($r)."\n";
$u=\App\Models\User::find(1);
echo "B_aktif=".(int)\Modules\Vip\Services\VipService::active(1)["level"]."\n";
echo "C_privilege30_def=".json_encode(\Modules\Vip\Services\VipService::privilegeDef(7,30))."\n";
echo "D_hides=".json_encode(\Modules\Vip\Services\VipService::hidesRanking($u))."\n";
echo "E_via_featurecall=".json_encode(\App\Support\FeatureCalls::call("vip.privilege_has", false, 1, 30))."\n";
' 2>&1 | grep -E "^[A-E]_" | cut -c1-220
echo "DIAG_SELESAI"
