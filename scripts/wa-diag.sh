#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
T=$(docker exec $C php artisan tinker --execute='$u=App\Models\User::query()->find(56); echo $u->createToken("diag")->plainTextToken;' 2>/dev/null | tail -1)
echo "== cari 100001 dari akun 56 =="
curl -s -m 20 -H "Authorization: Bearer $T" -H "Accept: application/json" "https://api.yahllaachat.my.id/api/search/users?keywords=100001" | python3 -c "
import sys,json
d=json.load(sys.stdin); rows=d.get('data') or []
print('hasil:',len(rows))
for r in rows[:3]: print(' -',r.get('id'),r.get('name'),(r.get('special_id') or {}).get('value') if isinstance(r.get('special_id'),dict) else None)"
echo "== cari 111111 dari akun 1 =="
T1=$(docker exec $C php artisan tinker --execute='$u=App\Models\User::query()->find(1); echo $u->createToken("diag")->plainTextToken;' 2>/dev/null | tail -1)
curl -s -m 20 -H "Authorization: Bearer $T1" -H "Accept: application/vnd.github+json" -H "Accept: application/json" "https://api.yahllaachat.my.id/api/search/users?keywords=111111" | python3 -c "
import sys,json
d=json.load(sys.stdin); rows=d.get('data') or []
print('hasil:',len(rows))
for r in rows[:3]: print(' -',r.get('id'),r.get('name'))"
