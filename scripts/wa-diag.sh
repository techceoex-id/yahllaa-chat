#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
docker exec $C php artisan tinker --execute='
$u = App\Models\User::query()->find(1);
$tok = $u->createToken("diag")->plainTextToken;
echo "TOKEN=".$tok."\n";
' 2>&1 | grep TOKEN= | sed 's/TOKEN=//' > /tmp/tok.txt
T=$(cat /tmp/tok.txt)
echo "token len: ${#T}"
curl -s -H "Authorization: Bearer $T" -H "Accept: application/json" https://api.yahllaachat.my.id/api/v1/vip -o /tmp/vip.json -w "http: %{http_code}\n"
docker cp /tmp/vip.json $C:/tmp/vip.json >/dev/null 2>&1 || true
docker exec $C php artisan tinker --execute='
$j = json_decode(file_get_contents("/tmp/vip.json"), true);
echo "top keys: ".implode(",", array_keys($j))."\n";
$body = $j["data"] ?? $j;
echo "body keys: ".implode(",", array_keys($body))."\n";
$bad=[];
$walk = function($v, $path) use (&$walk, &$bad) {
  if (is_array($v)) { foreach ($v as $k => $x) $walk($x, $path === "" ? (string) $k : $path.".".$k); return; }
  if (preg_match("/(^|\.)(level|price|days|kind|active_level)$/", $path) && !is_int($v)) $bad[] = $path."=".var_export($v, true);
};
$walk($body, "");
echo "bad=".count($bad)."\n";
echo implode("\n", array_slice($bad, 0, 15))."\n";
' 2>&1 | tail -22
docker exec $C php artisan tinker --execute='App\Models\PersonalAccessToken::query()->where("name","diag")->delete();' >/dev/null 2>&1 || true
