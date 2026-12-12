#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan tinker --execute='
$u=\App\Models\User::find(1);
echo "VIP aktif: ".(int)\Modules\Vip\Services\VipService::active(1)["level"]."\n";
echo "privilegeHas(18): ".json_encode(\Modules\Vip\Services\VipService::privilegeHas($u,18))."\n";
echo "privilegeColor: ".json_encode(\Modules\Vip\Services\VipService::privilegeColor($u))."\n";
echo "getColorName: ".json_encode(\App\Helpers\UserPackHelper::getColorName($u))."\n";
echo "baris vip_wares chat_color/name:\n";
foreach (\DB::table("f_vip__wares")->whereIn("item",["chat_color","name"])->orderBy("level")->get(["level","item","type","value"]) as $r) echo "  ".json_encode($r)."\n";
echo "privilege 18 tiap level:\n";
foreach (\DB::table("f_vip__privileges")->where("kind",18)->get() as $r) echo "  ".json_encode($r)."\n";
$res = (new \App\Http\Resources\V1UserResource($u))->toArray(request());
foreach (["name_color","nameColor","ncolor","color_name","vip_color"] as $k) if (array_key_exists($k,$res)) echo "resource[$k]=".json_encode($res[$k])."\n";
echo "kunci resource berbau warna/vip: ".implode(",", array_filter(array_keys($res), fn($k)=>preg_match("/color|vip|badge/i",$k)))."\n";
' 2>&1 | grep -vE "^\s*$|WARNING|Array to string|INFO" | tail -24
echo "DIAG_SELESAI"
