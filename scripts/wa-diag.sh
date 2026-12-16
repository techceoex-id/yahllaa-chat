#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
docker exec $C php artisan tinker --execute='
$u = App\Models\User::query()->find(1);
echo "TOKEN=".$u->createToken("diag")->plainTextToken."\n";
' 2>&1 | grep TOKEN= | sed 's/TOKEN=//' > /tmp/tok.txt
T=$(cat /tmp/tok.txt)
for U in "api/users/details?id=1" "api/users/1"; do
  echo "== $U"
  curl -s -H "Authorization: Bearer $T" -H "Accept: application/json" "https://api.yahllaachat.my.id/$U" -o /tmp/p.json -w "http: %{http_code}\n"
  python3 - <<'PY'
import json
try:
    j=json.load(open('/tmp/p.json'))
except Exception as e:
    print('bukan json'); raise SystemExit
d=j.get('data')
row=d[0] if isinstance(d,list) and d else d
if not isinstance(row,dict): print('bentuk lain'); raise SystemExit
print('special keys:', [k for k in row.keys() if 'special' in k or 'id_' in k])
sp=row.get('special_id')
print('special_id:', json.dumps(sp)[:220] if sp else sp)
ex=row.get('extras')
if isinstance(ex,dict): print('extras special:', json.dumps(ex.get('special_id'))[:200], '| id_style:', json.dumps(ex.get('id_style'))[:120])
PY
done
echo "== payload keys server =="
docker exec $C sh -c 'grep -rn "UserPayload::extend(" /app/Modules /app/app 2>/dev/null | sed "s#/app/##" | head -12'
docker exec $C php artisan tinker --execute='App\Models\PersonalAccessToken::query()->where("name","diag")->delete();' >/dev/null 2>&1 || true
