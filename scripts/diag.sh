#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
echo "container: $C"
echo "--- /api/rooms sebelum ---"
docker exec "$C" curl -s -o /dev/null -w "http %{http_code}\n" http://127.0.0.1:8000/api/rooms
echo "--- feature list sebelum ---"
docker exec "$C" php artisan feature:list 2>&1 | grep -Ei "voice|emoji|music|disabled|enabled" | head -12
echo "--- kunci tanda tangan ---"
docker exec "$C" sh -c 'ls -l /var/local/keys/local-signing.key 2>&1 | tail -1'
CODE=$(docker exec "$C" curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:8000/api/rooms)
if [ "$CODE" != "200" ]; then
  echo "--- /api/rooms $CODE: tanda tangan ulang ---"
  docker exec "$C" sh -c 'FEATURE_LOCAL_SIGNING_KEY=/var/local/keys/local-signing.key php artisan feature:catalogue voice_rooms --sign-local 2>&1 | tail -4'
  docker exec "$C" php artisan feature:clear 2>&1 | tail -2
  docker exec "$C" php artisan feature:cache 2>&1 | tail -2
  docker exec "$C" php artisan cache:clear 2>&1 | tail -2
  docker exec "$C" php artisan octane:reload 2>&1 | tail -2
  sleep 5
else
  echo "--- /api/rooms 200: rute hidup, tidak perlu tanda tangan ulang ---"
fi
echo "--- feature list sesudah ---"
docker exec "$C" php artisan feature:list 2>&1 | grep -Ei "voice|emoji|music|disabled|enabled" | head -12
echo "--- /api/rooms sesudah ---"
docker exec "$C" curl -s -o /dev/null -w "http %{http_code}\n" http://127.0.0.1:8000/api/rooms
echo "--- isi balasan (10 room pertama) ---"
docker exec "$C" curl -s http://127.0.0.1:8000/api/rooms | head -c 400
echo
echo "DIAG_SELESAI"
