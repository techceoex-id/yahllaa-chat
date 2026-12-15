#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== status awal =="
docker exec $C php artisan module:list 2>/dev/null | grep -iE "Vip|VipCenter" | head -4
echo "== enable Vip, disable VipCenter =="
docker exec $C php artisan module:enable Vip --no-interaction 2>&1 | tail -3
docker exec $C php artisan module:disable VipCenter --no-interaction 2>&1 | tail -3
docker exec $C php artisan optimize:clear >/dev/null 2>&1 || true
timeout 120 docker exec "$C" php artisan feature:cache --no-interaction < /dev/null 2>&1 | tail -2
timeout 90 docker exec "$C" php artisan octane:reload < /dev/null >/dev/null 2>&1 || true
sleep 4
echo "== status sesudah =="
docker exec $C php artisan module:list 2>/dev/null | grep -iE "Vip|VipCenter" | head -4
echo "== route =="
docker exec $C php artisan route:list --path=v1/vip 2>/dev/null | head -4
echo "== payload =="
docker exec $C php artisan tinker --execute='
$u = App\Models\User::query()->find(1);
echo "TOKEN=".$u->createToken("diag")->plainTextToken."\n";
' 2>&1 | grep TOKEN= | sed 's/TOKEN=//' > /tmp/tok.txt
T=$(cat /tmp/tok.txt)
curl -s -H "Authorization: Bearer $T" -H "Accept: application/json" https://api.yahllaachat.my.id/api/v1/vip -o /tmp/vip.json -w "http: %{http_code}\n"
docker cp /tmp/vip.json $C:/tmp/vip.json >/dev/null 2>&1 || true
docker exec $C php artisan tinker --execute='
$j = json_decode(file_get_contents("/tmp/vip.json"), true);
$b = $j["data"] ?? $j;
echo "body: ".implode(",", array_keys($b))."\n";
$lv = $b["levels"][0] ?? [];
echo "level0: level=".var_export($lv["level"] ?? "TIDAK ADA", true)." price=".var_export($lv["price"] ?? "-", true)." days=".var_export($lv["days"] ?? "-", true)." privs=".count($lv["privileges"] ?? [])."\n";
$k = $lv["privileges"][0]["kind"] ?? null;
echo "kind0=".var_export($k, true)." (".gettype($k).")\n";
' 2>&1 | tail -6
docker exec $C php artisan tinker --execute='App\Models\PersonalAccessToken::query()->where("name","diag")->delete();' >/dev/null 2>&1 || true
