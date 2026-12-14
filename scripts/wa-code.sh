#!/usr/bin/env bash
set -u
URL="${WA_CODE_URL:?url kosong}"
C=$(for x in $(docker ps --format '{{.Names}}'); do docker exec "$x" sh -lc 'command -v php >/dev/null 2>&1' 2>/dev/null && echo "$x" && break; done)
[ -z "${C:-}" ] && { echo "container php tidak ditemukan"; exit 1; }
D=$(docker exec "$C" sh -lc 'for d in /var/www/html /app /srv /var/www/*/; do [ -f "$d/artisan" ] && echo "$d" && break; done')
[ -z "${D:-}" ] && { echo "dir laravel tidak ditemukan"; exit 1; }
echo "container=$C dir=$D"
curl -fsSL "$URL" -o /tmp/wa_route.php || { echo "gagal unduh kode"; exit 1; }
echo "bytes: $(wc -c < /tmp/wa_route.php)"
docker cp /tmp/wa_route.php "$C:$D/routes/whatsapp.php.new"
if docker exec "$C" php -l "$D/routes/whatsapp.php.new" 2>&1 | tail -2; then
  docker exec "$C" sh -lc "mv -f '$D/routes/whatsapp.php.new' '$D/routes/whatsapp.php'"
  echo "kode terpasang"
else
  echo "sintaks salah, dibatalkan"; docker exec "$C" sh -lc "rm -f '$D/routes/whatsapp.php.new'"; exit 1
fi
AKEY=$(tr -d '\r\n' < /opt/web-ai/.authkey 2>/dev/null)
if [ -n "${AKEY:-}" ]; then
  docker exec -e AK="$AKEY" -e F="$D/.env" "$C" sh -c '
up() { k="$1"; v="$2"; if grep -q "^$k=" "$F"; then sed -i "s|^$k=.*|$k=$v|" "$F"; else printf "%s=%s\n" "$k" "$v" >> "$F"; fi; }
up AI_CHAT_URL "https://ai.yahllaachat.my.id/api/chat"
up AI_AUTH_KEY "$AK"
grep -c "^AI_" "$F"
'
else echo "authkey AI tidak ada"; fi
docker exec -w "$D" "$C" php artisan route:clear 2>&1 | tail -1
docker exec -w "$D" "$C" php artisan config:clear 2>&1 | tail -1
echo "route_hits: $(docker exec -w "$D" "$C" php artisan route:list 2>/dev/null | grep -c 'webhook/whatsapp')"
SES=$(node -e '
const fs=require("fs"),crypto=require("crypto");
const k=fs.readFileSync("/opt/web-ai/.authkey","utf8").trim();
const o={name:"Pelanggan WhatsApp",email:"wa@yahllaachat.my.id",picture:"",sub:"wa-test",exp:Date.now()+31536000000};
const p=Buffer.from(JSON.stringify(o)).toString("base64url");
process.stdout.write(p+"."+crypto.createHmac("sha256",k).update(p).digest("base64url"));
' 2>/dev/null)
echo "sesi_len=${#SES}"
curl -s -m 45 -X POST https://ai.yahllaachat.my.id/api/chat -H "Content-Type: application/json" -H "Cookie: yh_sesi=$SES" -d '{"messages":[{"role":"user","content":"Halo, siapa pemilik aplikasi Yahllaa Chat? Jawab satu kalimat saja."}]}' | head -c 400
echo
rm -f /tmp/wa_route.php
