#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
T=$(docker exec $C php artisan tinker --execute='$u=App\Models\User::query()->find(1); echo $u->createToken("diag")->plainTextToken;' 2>/dev/null | tail -1)
echo "== binding =="
docker exec $C php artisan tinker --execute='echo get_class(app(App\Contracts\DisplayId::class));' 2>/dev/null | tail -1
echo "== worn sekarang =="
docker exec $C php artisan tinker --execute='foreach (DB::table("special_id_owners") as $r) { echo $r->user_id." ware=".$r->ware_id." worn=".$r->worn." exp=".$r->expires_at."\n"; }' 2>/dev/null | tail -5
echo "== cari keywords=100001 =="
curl -s -m 20 -H "Authorization: Bearer $T" -H "Accept: application/json" "https://api.yahllaachat.my.id/api/search/users?keywords=100001" | head -c 400; echo
echo "== cari keywords=1 =="
curl -s -m 20 -H "Authorization: Bearer $T" -H "Accept: application/json" "https://api.yahllaachat.my.id/api/search/users?keywords=1" | head -c 200; echo
