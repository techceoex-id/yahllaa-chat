#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
TOK=$(docker exec "$C" php artisan tinker --execute='
$u=\App\Models\User::find(1);
$t=$u->createToken("diag-hide-ranking");
echo "TOKEN=".$t->accessToken->id."|".$t->plainTextToken;
' 2>/dev/null | grep -o "TOKEN=.*" | sed 's/^TOKEN=//')
TID=$(echo "$TOK" | cut -d'|' -f1)
PT=$(echo "$TOK" | cut -d'|' -f2)
echo "A_token_id=$TID"
for CL in 1 2 3; do
  R=$(docker exec "$C" curl -s -X POST "http://127.0.0.1:8000/api/v2/ranking" -H "Authorization: Bearer $PT" -H "Accept: application/json" -d "class=$CL&type=1")
  echo "B_class$CL $(echo "$R" | python3 -c "
import json,sys
d=json.load(sys.stdin)
d=d.get('data',d)
rows=[]
for k in ('top','other'):
    rows+= d.get(k) or []
me=[r for r in rows if str(r.get('user_id'))=='1']
print('rows',len(rows),'| uid1:', json.dumps({k:me[0].get(k) for k in ('name','avatar','color_name','hidden','frame')}) if me else 'tidak ada')
" 2>&1 | cut -c1-220)"
done
docker exec "$C" php artisan tinker --execute="\Laravel\Sanctum\PersonalAccessToken::find($TID)?->delete();" >/dev/null 2>&1
echo "C_token_dihapus=$TID"
echo "DIAG_SELESAI"
