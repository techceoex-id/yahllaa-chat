#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
T=$(docker exec $C php artisan tinker --execute='$u=App\Models\User::query()->find(1); echo $u->createToken("diag")->plainTextToken;' 2>/dev/null | tail -1)
echo "== uji dengan login =="
for p in "room-countries?with_rooms=1" "rooms?page=1&country_id=&search=&filter=" "v1/vip" "v2/special-ids" "users/1"; do
  printf "%s -> " "$p"; curl -s -o /dev/null -m 20 -w "%{http_code}\n" -H "Authorization: Bearer $T" -H "Accept: application/json" "https://api.yahllaachat.my.id/api/$p"
done
echo "== negara aktif =="
curl -s -m 20 -H "Authorization: Bearer $T" -H "Accept: application/json" "https://api.yahllaachat.my.id/api/room-countries?with_rooms=1" | head -c 300; echo
echo "== redis =="
docker exec appgo-redis-1 redis-cli info persistence | grep rdb_last_bgsave_status
df -h / | tail -1
