#!/bin/sh
echo "--- tinker ---"
php artisan tinker --execute='
$u = \App\Models\User::find(1);
$vips = \Modules\Vip\Services\VipService::userVips($u);
foreach ($vips as $v) echo "MEMO lv=".$v["level"]." sw=".substr(json_encode($v["switches"]),0,200)."\n";
$page = \Modules\Vip\Services\VipService::page($u);
foreach ($page["levels"] as $lv) { if (empty($lv["worn"])) continue; $o=[]; foreach ($lv["privileges"] as $p) $o[]=$p["kind"]."=".(!empty($p["on"])?"1":"0"); echo "PAGE lv=".$lv["level"]." ".implode(",",$o)."\n"; }
' 2>&1 | grep -E "^MEMO |^PAGE " | cut -c1-260
echo "--- http ---"
php artisan tinker --execute='
$u = \App\Models\User::find(1); $t = $u->createToken("diag2")->plainTextToken; echo "TOKEN=".$t."\n";
' 2>&1 | grep "^TOKEN=" | head -1 > /tmp/t.txt
T=$(sed "s/^TOKEN=//" /tmp/t.txt)
curl -s -H "Accept: application/json" -H "Authorization: Bearer $T" "http://127.0.0.1:8000/api/v1/vip" -o /tmp/v.json
php -r '$j=json_decode(file_get_contents("/tmp/v.json"),true); $d=$j["data"]??$j; foreach(($d["levels"]??[]) as $lv){ if(empty($lv["worn"])) continue; $o=[]; foreach($lv["privileges"] as $p) $o[]=$p["kind"]."=".(!empty($p["on"])?"1":"0"); echo "HTTP lv=".$lv["level"]." ".implode(",",$o)."\n"; }' 2>&1 | cut -c1-260
php artisan tinker --execute='\Laravel\Sanctum\PersonalAccessToken::where("name","diag2")->delete();' >/dev/null 2>&1
echo "--- ai ---"
curl -s -m 20 https://ai.yahllaachat.my.id/ | grep -o -E "(src|href)=\"[^\"]*(avatar|logo|icon)[^\"]*\"" | head -8 | cut -c1-200
