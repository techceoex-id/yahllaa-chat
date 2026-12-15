#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== route v1/vip sekarang =="
docker exec $C php artisan route:list --path=v1/vip 2>/dev/null | head -12
echo "== bersihkan cache route =="
docker exec $C php artisan optimize:clear 2>&1 | tail -6
timeout 90 docker exec "$C" php artisan octane:reload < /dev/null >/dev/null 2>&1 || docker restart "$C" >/dev/null 2>&1 || true
sleep 4
echo "== route v1/vip sesudah =="
docker exec $C php artisan route:list --path=v1/vip 2>/dev/null | head -12
echo "== payload sesudah =="
docker exec $C php artisan tinker --execute='
$u = App\Models\User::query()->find(1);
$tok = $u->createToken("diag")->plainTextToken;
echo "TOKEN=".$tok."\n";
' 2>&1 | grep TOKEN= | sed 's/TOKEN=//' > /tmp/tok.txt
T=$(cat /tmp/tok.txt)
curl -s -H "Authorization: Bearer $T" -H "Accept: application/json" https://api.yahllaachat.my.id/api/v1/vip -o /tmp/vip.json -w "http: %{http_code}\n"
docker cp /tmp/vip.json $C:/tmp/vip.json >/dev/null 2>&1 || true
docker exec $C php artisan tinker --execute='
$j = json_decode(file_get_contents("/tmp/vip.json"), true);
echo "top: ".implode(",", array_keys($j))."\n";
$b = $j["data"] ?? $j;
echo "body: ".implode(",", array_keys($b))."\n";
$lv = $b["levels"][0] ?? [];
echo "level0 keys: ".implode(",", array_keys($lv))."\n";
echo "level0 level=".var_export($lv["level"] ?? "TIDAK ADA", true)." price=".var_export($lv["price"] ?? "TIDAK ADA", true)." days=".var_export($lv["days"] ?? "TIDAK ADA", true)."\n";
' 2>&1 | tail -8
docker exec $C php artisan tinker --execute='App\Models\PersonalAccessToken::query()->where("name","diag")->delete();' >/dev/null 2>&1 || true
