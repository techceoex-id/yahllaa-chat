#!/bin/sh
php artisan tinker --execute='
$u = \App\Models\User::find(1);
$t = $u->createToken("diag")->plainTextToken;
echo "TOKEN=".$t."\n";
' 2>&1 | grep "^TOKEN=" | head -1 > /tmp/tok.txt
TOKEN=$(sed "s/^TOKEN=//" /tmp/tok.txt)
curl -s -H "Accept: application/json" -H "Authorization: Bearer $TOKEN" "http://127.0.0.1:8000/api/v1/vip" -o /tmp/vip.json
php -r '
$j = json_decode(file_get_contents("/tmp/vip.json"), true);
$d = $j["data"] ?? $j;
echo "ACTIVE=".json_encode($d["active_level"] ?? null)."\n";
foreach (($d["levels"] ?? []) as $lv) {
  if (empty($lv["worn"])) continue;
  $on = []; foreach ($lv["privileges"] as $p) { $on[] = $p["kind"]."=".(!empty($p["on"]) ? "1" : "0"); }
  echo "API lv=".$lv["level"]." on=".implode(",", $on)."\n";
}
' 2>&1 | cut -c1-400
php artisan tinker --execute='
\Laravel\Sanctum\PersonalAccessToken::where("name","diag")->delete();
' >/dev/null 2>&1
echo "SELESAI"
