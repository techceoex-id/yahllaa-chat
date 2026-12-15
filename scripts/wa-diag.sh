#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== tanda tangan ulang VoiceRooms =="
docker exec $C sh -lc 'FEATURE_LOCAL_SIGNING_KEY=/var/local/keys/local-signing.key php artisan feature:catalogue voice_rooms --sign-local 2>&1 | tail -5'
docker exec $C sh -lc 'php artisan feature:clear 2>&1 | tail -2; php artisan feature:cache 2>&1 | tail -6'
docker exec $C sh -lc 'php artisan cache:clear 2>&1 | tail -1'
echo "== modul setelah =="
docker exec $C php artisan module:list 2>/dev/null | grep -E "VoiceRooms|Vip|VipCenter|Emoji|Music"
echo "== rooms =="
docker exec $C sh -c 'curl -s -o /dev/null -w "rooms %{http_code}\n" http://127.0.0.1:8000/api/rooms'
echo "== route vip =="
docker exec $C php artisan route:list 2>/dev/null | grep -iE "v2/vip|vip/" | head -12
echo "== api vip =="
for p in v2/vip v2/vip/center v2/vip/privileges v2/vip/store; do docker exec $C sh -c "curl -s -o /dev/null -w '$p %{http_code}\n' http://127.0.0.1:8000/api/$p"; done
