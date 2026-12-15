#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== status modul =="
docker exec $C php artisan module:list 2>&1 | grep -iE "special|\[Disabled\]"
echo "== rute api v2 special =="
docker exec $C php artisan route:list 2>&1 | grep -iE "v2/special" | head -6
echo "== http internal =="
docker exec $C sh -c 'curl -s -o /dev/null -w "v2/special-ids %{http_code}\n" http://127.0.0.1:8000/api/v2/special-ids'
echo "== jawaban controller =="
docker exec $C php artisan tinker --execute='
$u=\App\Models\User::query()->find(4); auth()->login($u);
$c=app(\Modules\SpecialId\Http\Controllers\Api\V1\SpecialIdController::class);
$j=json_decode($c->index(request())->getContent(), true);
echo "code=".json_encode($j["code"]??null)."\n";
$d=$j["data"]??[];
echo "categories=".count($d["categories"]??[])." wares=".count($d["wares"]??[])." mine=".count($d["mine"]??[])."\n";
$w=$d["wares"][0]??null;
if($w) echo "keys: ".implode(",", array_keys($w))."\n";
if($w) echo json_encode($w, JSON_UNESCAPED_SLASHES)."\n";
' 2>&1 | tail -12
