#!/bin/sh
# Folder /privacy/ dan /terms/ disajikan dari index.html-nya masing-masing.
# Aman diulang. Hanya mengubah blok halaman depan di host www.
set -e
F=/opt/server/Caddyfile
cp -a "$F" "$F.bak-priv-$(date +%s)"
python3 - <<'PY'
p='/opt/server/Caddyfile'
s=open(p).read()
old="\t\troot * /srv/unduh/www\n\t\ttry_files {path} /index.html\n\t\tfile_server"
new="\t\troot * /srv/unduh/www\n\t\ttry_files {path} {path}/index.html /index.html\n\t\tfile_server"
if new in s:
    print('sudah ada, lewati'); raise SystemExit
assert s.count(old)==1, 'blok halaman depan tidak ketemu atau ganda: %d' % s.count(old)
with open(p,'w') as f: f.write(s.replace(old,new))
print('diubah')
PY
docker exec appgo-caddy-1 caddy validate --config /etc/caddy/Caddyfile 2>&1 | tail -1
docker restart appgo-caddy-1 >/dev/null
sleep 8
for u in "" privacy/ terms/ download/ Shop techceoex.id sitemap.xml; do
  printf '/%s -> ' "$u"; curl -s -o /dev/null -m 20 -w '%{http_code} %{size_download}\n' "https://www.yahllaachat.my.id/$u"
done
curl -s -o /dev/null -w 'api/health %{http_code}\n' https://api.yahllaachat.my.id/api/health
