#!/usr/bin/env bash
set -u
echo "== user =="; id -un
echo "== opt =="; ls -la /opt 2>&1 | head -15
echo "== webai =="; ls -la /opt/web-ai 2>&1 | head -15
echo "== find =="; find /opt /root /srv /home -maxdepth 3 -name ".authkey" 2>/dev/null | head
P=$(pgrep -f "node server.js" | head -1)
if [ -n "${P:-}" ]; then echo "== proc =="; echo "pid=$P cwd=$(readlink /proc/$P/cwd 2>/dev/null)"; echo "== envnames =="; tr '\0' '\n' < /proc/$P/environ 2>/dev/null | cut -d= -f1 | sort | head -25; fi
AKEY=""
for cand in /opt/web-ai/.authkey /opt/web-ai/authkey /opt/webai/.authkey; do
  if [ -f "$cand" ]; then AKEY=$(tr -d '\r\n' < "$cand"); echo "authkey_src=$cand len=${#AKEY}"; break; fi
done
if [ -z "$AKEY" ] && [ -n "${P:-}" ]; then
  CW=$(readlink /proc/$P/cwd 2>/dev/null || echo "")
  for cand in "$CW/.authkey" "$CW/authkey"; do
    if [ -f "$cand" ]; then AKEY=$(tr -d '\r\n' < "$cand"); echo "authkey_src=$cand len=${#AKEY}"; break; fi
  done
fi
C=$(for x in $(docker ps --format '{{.Names}}'); do docker exec "$x" sh -lc 'command -v php >/dev/null 2>&1' 2>/dev/null && echo "$x" && break; done)
D=$(docker exec "$C" sh -lc 'for d in /var/www/html /app /srv /var/www/*/; do [ -f "$d/artisan" ] && echo "$d" && break; done')
echo "container=$C dir=$D"
if [ -n "$AKEY" ]; then
  docker exec -e AK="$AKEY" -e F="$D/.env" "$C" sh -c '
up() { k="$1"; v="$2"; if grep -q "^$k=" "$F"; then sed -i "s|^$k=.*|$k=$v|" "$F"; else printf "%s=%s\n" "$k" "$v" >> "$F"; fi; }
up AI_CHAT_URL "https://ai.yahllaachat.my.id/api/chat"
up AI_AUTH_KEY "$AK"
grep -c "^AI_" "$F"
'
  docker exec -w "$D" "$C" php artisan config:clear 2>&1 | tail -1
  AK="$AKEY" node -e '
const crypto=require("crypto");
const k=process.env.AK||"";
const o={name:"Pelanggan WhatsApp",email:"wa@yahllaachat.my.id",picture:"",sub:"wa-test",exp:Date.now()+31536000000};
const p=Buffer.from(JSON.stringify(o)).toString("base64url");
process.stdout.write(p+"."+crypto.createHmac("sha256",k).update(p).digest("base64url"));
' > /tmp/ses.txt 2>/dev/null
  SES=$(tr -d '\r\n' < /tmp/ses.txt); rm -f /tmp/ses.txt
  echo "sesi_len=${#SES}"
  curl -s -m 45 -X POST https://ai.yahllaachat.my.id/api/chat -H "Content-Type: application/json" -H "Cookie: yh_sesi=$SES" -d '{"messages":[{"role":"user","content":"Halo, siapa pemilik aplikasi Yahllaa Chat? Jawab satu kalimat saja."}]}' | head -c 300
  echo
else
  echo "authkey tidak ditemukan"
  if [ -n "${P:-}" ]; then echo "llm_key_len=$(tr '\0' '\n' < /proc/$P/environ 2>/dev/null | grep -c '^LLM_KEY=')"; fi
fi
