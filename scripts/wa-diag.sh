#!/usr/bin/env bash
set -u
C=$(for x in $(docker ps --format '{{.Names}}'); do docker exec "$x" sh -lc 'command -v php >/dev/null 2>&1' 2>/dev/null && echo "$x" && break; done)
D=$(docker exec "$C" sh -lc 'for d in /var/www/html /app /srv /var/www/*/; do [ -f "$d/artisan" ] && echo "$d" && break; done')
echo "container=$C dir=$D"
docker exec "$C" sh -lc "ls -la $D/.authkey $D/authkey 2>&1 | head -5; command -v node >/dev/null && echo node_ok || echo node_tidak_ada"
AKEY=$(docker exec "$C" sh -lc "cat $D/.authkey 2>/dev/null" | tr -d '\r\n')
echo "authkey_len=${#AKEY}"
if [ -z "$AKEY" ]; then
  AKEY=$(docker exec "$C" sh -lc "cat $D/authkey 2>/dev/null" | tr -d '\r\n'); echo "authkey2_len=${#AKEY}"
fi
if [ -n "$AKEY" ]; then
  docker exec -e AK="$AKEY" -e F="$D/.env" "$C" sh -c '
up() { k="$1"; v="$2"; if grep -q "^$k=" "$F"; then sed -i "s|^$k=.*|$k=$v|" "$F"; else printf "%s=%s\n" "$k" "$v" >> "$F"; fi; }
up AI_CHAT_URL "http://127.0.0.1:8080/api/chat"
up AI_AUTH_KEY "$AK"
grep -c "^AI_" "$F"
'
  docker exec -w "$D" "$C" php artisan config:clear 2>&1 | tail -1
  docker exec -e AK="$AKEY" "$C" sh -lc 'AK="$AK" node -e "
const crypto=require(\"crypto\");
const o={name:\"Pelanggan WhatsApp\",email:\"wa@yahllaachat.my.id\",picture:\"\",sub:\"wa-test\",exp:Date.now()+31536000000};
const p=Buffer.from(JSON.stringify(o)).toString(\"base64url\");
process.stdout.write(p+\".\"+crypto.createHmac(\"sha256\",process.env.AK).update(p).digest(\"base64url\"));
"' > /tmp/ses.txt 2>/tmp/ses.err
  SES=$(tr -d '\r\n' < /tmp/ses.txt); echo "sesi_len=${#SES}"; head -c 120 /tmp/ses.err; rm -f /tmp/ses.txt /tmp/ses.err
  if [ -n "$SES" ]; then
    echo "== uji AI lewat localhost =="
    docker exec "$C" sh -lc "curl -s -m 45 -X POST http://127.0.0.1:8080/api/chat -H 'Content-Type: application/json' -H 'Cookie: yh_sesi=$SES' -d '{\"messages\":[{\"role\":\"user\",\"content\":\"Siapa pemilik aplikasi Yahllaa Chat? Satu kalimat.\"}]}' | head -c 300"
    echo
  fi
else
  echo "authkey container tidak ada"
fi
