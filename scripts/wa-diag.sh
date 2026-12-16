#!/usr/bin/env bash
set -u
echo "== disk =="; df -h / | tail -1
echo "== restart container app =="
docker restart appgo-appgo-app-1 2>&1 | tail -1
for i in $(seq 1 12); do
  sleep 8
  CODE=$(curl -s -o /dev/null -m 10 -w "%{http_code}" "https://api.yahllaachat.my.id/up")
  echo "cek $i: $CODE"
  [ "$CODE" = "200" ] && break
done
echo "== log app =="
docker logs --tail 6 appgo-appgo-app-1 2>&1 | cut -c1-180
echo "== modul =="
docker exec appgo-appgo-app-1 php artisan module:list 2>/dev/null | grep -c "\[Enabled\]"
docker exec appgo-appgo-app-1 php artisan module:list 2>/dev/null | grep "\[Disabled\]" | head -4
echo "== uji endpoint =="
curl -s -o /dev/null -m 15 -w "room-countries: %{http_code}\n" "https://api.yahllaachat.my.id/api/room-countries?with_rooms=1"
