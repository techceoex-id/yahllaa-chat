#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan tinker --execute='
\DB::table("f_vip__bag")->where("user_id",1)->update(["is_worn"=>0]);
\DB::table("f_vip__bag")->where("user_id",1)->where("level",7)->update(["is_worn"=>1]);
$r1=\DB::table("f_vip__bag")->where("user_id",1)->where("level",1)->first();
$sw=json_decode($r1->switches,true); $sw["18"]=false;
\DB::table("f_vip__bag")->where("id",$r1->id)->update(["switches"=>json_encode($sw)]);
$r7=\DB::table("f_vip__bag")->where("user_id",1)->where("level",7)->first();
$s7=json_decode($r7->switches,true); $s7["18"]=true;
\DB::table("f_vip__bag")->where("id",$r7->id)->update(["switches"=>json_encode($s7)]);
\Modules\Vip\Services\VipService::forget(1);
\App\Support\IdentityAttributes::changed(1);
foreach (\DB::table("f_vip__bag")->where("user_id",1)->get(["level","is_worn","switches"]) as $r) echo "A_bag ".json_encode($r)."\n";
echo "B_aktif=".(int)\Modules\Vip\Services\VipService::active(1)["level"]."\n";
echo "C_ncolor=".json_encode(\App\Support\IdentityAttributes::snapshot(1)["ncolor"] ?? null)."\n";
$u=\App\Models\User::find(1);
echo "D_matikan_vip1=".json_encode(\Modules\Vip\Services\VipService::setSwitch($u,18,false,1))."\n";
\Modules\Vip\Services\VipService::forget(1);
echo "E_ncolor_setelah_vip1_mati=".json_encode(\App\Support\IdentityAttributes::snapshot(1)["ncolor"] ?? null)."\n";
' 2>&1 | grep -E "^[A-E]_" | cut -c1-260
echo "DIAG_SELESAI"
