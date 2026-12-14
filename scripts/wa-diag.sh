#!/usr/bin/env bash
set -u
PHP=appgo-appgo-app-1
T=$(docker exec "$PHP" sh -lc "grep ^WHATSAPP_TOKEN= /app/.env | cut -d= -f2-" | tr -d '\r\n')
PID=1584147618106688
B="https://graph.facebook.com/v21.0"
echo "== profil sekarang =="
curl -s -m 25 "$B/$PID/whatsapp_business_profile?fields=about,address,description,email,profile_picture_url,websites,vertical&access_token=$T" | head -c 800
echo
cat > /tmp/prof.json <<'JSON'
{"messaging_product":"whatsapp",
 "about":"Yahllaa Chat: voice room, game, dan toko koin resmi. Owner TechCeoEx.ID",
 "description":"Yahllaa Chat App oleh TechCeoEx.ID (EX CEO). Voice room, game, dan toko koin resmi.\nToko koin: https://api.yahllaachat.my.id/unduh/toko/\nKontak developer: https://api.yahllaachat.my.id/techceoex.id\nSaluran WhatsApp: https://whatsapp.com/channel/0029VbDuXAl8V0tiXa6erf1s",
 "email":"developerex100@gmail.com",
 "websites":["https://api.yahllaachat.my.id/unduh/toko/","https://api.yahllaachat.my.id/techceoex.id"],
 "vertical":"OTHER"}
JSON
echo "== kirim update =="
curl -s -m 30 -X POST "$B/$PID/whatsapp_business_profile" -H "Content-Type: application/json" -H "Authorization: Bearer $T" --data-binary @/tmp/prof.json | head -c 300
echo
echo "== profil setelah update =="
curl -s -m 25 "$B/$PID/whatsapp_business_profile?fields=about,description,email,websites,vertical,profile_picture_url&access_token=$T" | head -c 900
echo
