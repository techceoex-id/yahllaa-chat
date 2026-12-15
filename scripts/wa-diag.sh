#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
docker exec $C php artisan tinker --execute='
$u = App\Models\User::query()->find(1);
echo "TOKEN=".$u->createToken("diag")->plainTextToken."\n";
' 2>&1 | grep TOKEN= | sed 's/TOKEN=//' > /tmp/tok.txt
T=$(cat /tmp/tok.txt)
echo "== special-ids =="
curl -s -H "Authorization: Bearer $T" -H "Accept: application/json" https://api.yahllaachat.my.id/api/v2/special-ids -o /tmp/sid.json -w "http: %{http_code}\n"
head -c 300 /tmp/sid.json; echo
echo "== route =="
docker exec $C php artisan route:list --path=special-ids 2>/dev/null | head -8
echo "== log =="
docker exec $C sh -c 'tail -n 400 storage/logs/laravel.log 2>/dev/null | grep -iE "special|ERROR" | tail -12'
docker exec $C php artisan tinker --execute='App\Models\PersonalAccessToken::query()->where("name","diag")->delete();' >/dev/null 2>&1 || true
