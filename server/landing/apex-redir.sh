#!/bin/sh
# yahllaachat.my.id (tanpa www) dialihkan 301 ke www. Aman diulang.
set -e
F=/opt/server/Caddyfile
cp -a "$F" "$F.bak-apex-$(date +%s)"
python3 - <<'PY'
p='/opt/server/Caddyfile'
s=open(p).read()
if '\nyahllaachat.my.id {' in s:
    print('sudah ada, lewati'); raise SystemExit
s=s.rstrip('\n')+"\n\n# alamat tanpa www dialihkan ke www\nyahllaachat.my.id {\n\tredir https://www.yahllaachat.my.id{uri} 301\n}\n"
with open(p,'w') as f: f.write(s)
print('disisipkan')
PY
docker exec appgo-caddy-1 caddy validate --config /etc/caddy/Caddyfile 2>&1 | tail -1
docker restart appgo-caddy-1 >/dev/null
sleep 12
for u in https://yahllaachat.my.id/ https://yahllaachat.my.id/download/ https://yahllaachat.my.id/Shop https://www.yahllaachat.my.id/ https://api.yahllaachat.my.id/api/health; do
  printf '%s -> ' "$u"; curl -s -o /dev/null -m 20 -I -w '%{http_code} %{redirect_url}\n' "$u"
done
