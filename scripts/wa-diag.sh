#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== modul VoiceRooms =="
docker exec $C php artisan module:list 2>/dev/null | grep -iE "voicerooms|vip" | cut -c1-90
echo "== fitur aktif =="
docker exec $C sh -c 'ls /app/app/Features 2>/dev/null | head -5; php artisan feature:cache 2>&1 | tail -2'
echo "== rute hidup? =="
docker exec $C sh -c 'curl -s -o /dev/null -w "room-countries=%{http_code} " "http://127.0.0.1:8000/api/v1/rooms/room-countries?with_rooms=1"; curl -s -o /dev/null -w "rooms=%{http_code} " "http://127.0.0.1:8000/api/v1/rooms"; curl -s -o /dev/null -w "countries=%{http_code}\n" "http://127.0.0.1:8000/api/v1/rooms/room-countries"'
echo "== jumlah room terbuka =="
docker exec $C php artisan tinker --execute='foreach (["rooms"] as $t) { try { echo $t." total=".DB::table($t)->count()." open=".DB::table($t)->where("status",1)->count()."\n"; } catch (Throwable $e) { echo $t." err\n"; } }' 2>&1 | grep -E "^rooms" | tail -2
echo "== galat room-countries =="
docker exec $C sh -c 'grep -hiE "room-countries|room_countries" /app/storage/logs/laravel-2026-12-16.log 2>/dev/null | tail -5 | cut -c1-220'
