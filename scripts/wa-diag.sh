#!/usr/bin/env bash
set -u
PHP=appgo-appgo-app-1; D=/app
AKEY=$(docker exec web-ai sh -lc 'cat /app/.authkey' | tr -d '\r\n')
echo "authkey_len=${#AKEY}"
if [ -z "$AKEY" ]; then echo "authkey kosong"; exit 1; fi
docker exec -e AK="$AKEY" -e F="$D/.env" "$PHP" sh -c '
up() { k="$1"; v="$2"; if grep -q "^$k=" "$F"; then sed -i "s|^$k=.*|$k=$v|" "$F"; else printf "%s=%s\n" "$k" "$v" >> "$F"; fi; }
up AI_CHAT_URL "http://web-ai:8080/api/chat"
up AI_AUTH_KEY "$AK"
grep -c "^AI_" "$F"
'
docker exec -w "$D" "$PHP" php artisan config:clear 2>&1 | tail -1
SES=$(docker exec -e AK="$AKEY" web-ai node -e '
const crypto=require("crypto");
const o={name:"Pelanggan WhatsApp",email:"wa@yahllaachat.my.id",picture:"",sub:"wa-test",exp:Date.now()+31536000000};
const p=Buffer.from(JSON.stringify(o)).toString("base64url");
process.stdout.write(p+"."+crypto.createHmac("sha256",process.env.AK).update(p).digest("base64url"));
' | tr -d '\r\n')
echo "sesi_len=${#SES}"
echo "== uji AI dari container php =="
docker exec "$PHP" sh -lc "curl -s -m 45 -X POST http://web-ai:8080/api/chat -H 'Content-Type: application/json' -H 'Cookie: yh_sesi=$SES' -d '{\"messages\":[{\"role\":\"user\",\"content\":\"Siapa pemilik aplikasi Yahllaa Chat? Satu kalimat.\"}]}' | head -c 300"
echo
echo "== env laravel =="
docker exec "$PHP" sh -lc "grep -c '^AI_' /app/.env; grep -o '^AI_CHAT_URL=.*' /app/.env"
