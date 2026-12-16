#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
T=$(docker exec $C php artisan tinker --execute='$u=App\Models\User::query()->find(56); echo $u->createToken("diag")->plainTextToken;' 2>/dev/null | tail -1)
for q in 100001 111111 10; do
  echo "== v1/search?keywords=$q (akun 56) =="
  curl -s -m 20 -H "Authorization: Bearer $T" -H "Accept: application/json" "https://api.yahllaachat.my.id/api/v1/search?keywords=$q" | python3 -c "
import sys,json
d=json.load(sys.stdin); data=d.get('data') or {}
rows=data.get('user') if isinstance(data,dict) else data
rows=rows or []
print('hasil:',len(rows))
for r in rows[:3]: print(' -',r.get('id'),r.get('name'),'| uid:',r.get('uid'),'| special:',(r.get('special_id') or {}).get('value') if isinstance(r.get('special_id'),dict) else None)"
done
