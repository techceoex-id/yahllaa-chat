#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
T=$(docker exec $C php artisan tinker --execute='$u=App\Models\User::query()->find(1); echo $u->createToken("diag")->plainTextToken;' 2>/dev/null | tail -1)
echo "== room-countries =="
curl -s -H "Authorization: Bearer $T" -H "Accept: application/json" "https://api.yahllaachat.my.id/api/room-countries?with_rooms=1" | head -c 600; echo
echo "== rooms popular =="
curl -s -H "Authorization: Bearer $T" -H "Accept: application/json" "https://api.yahllaachat.my.id/api/rooms?page=1&country_id=&search=&filter=" | head -c 400; echo
echo "== jumlah room & negara di DB =="
docker exec $C php artisan tinker --execute='use Illuminate\Support\Facades\DB; echo "rooms=".DB::table("rooms")->count()." open=".DB::table("rooms")->where("status",1)->count()."\n"; echo "countries=".DB::table("countries")->count()."\n";' 2>&1 | tail -3
