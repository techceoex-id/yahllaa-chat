#!/usr/bin/env bash
set -u
PHP=appgo-appgo-app-1
T=$(docker exec "$PHP" sh -lc "grep ^WHATSAPP_TOKEN= /app/.env | cut -d= -f2-" | tr -d '\r\n')
B="https://graph.facebook.com/v21.0"
echo "== baca field username di nomor =="
curl -s -m 25 "$B/1584147618106688?fields=username,display_phone_number,verified_name&access_token=$T" | head -c 300; echo
echo "== baca field username di WABA =="
curl -s -m 25 "$B/2381399589371298?fields=username,name&access_token=$T" | head -c 300; echo
echo "== coba pesan username (POST) =="
curl -s -m 30 -X POST "$B/2381399589371298" -H "Authorization: Bearer $T" -d "username=official.yahllaa.chat" | head -c 400; echo
echo "== coba endpoint business username =="
curl -s -m 25 "$B/29419693681032779?fields=username&access_token=$T" | head -c 300; echo
