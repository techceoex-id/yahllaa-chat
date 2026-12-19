#!/bin/sh
# Alihkan kartu developer di host api ke www (301). Aman diulang.
set -e
F=/opt/server/Caddyfile
cp -a "$F" "$F.bak-redir-$(date +%s)"
python3 - <<'PY'
p='/opt/server/Caddyfile'
s=open(p).read()
mark='# kartu developer dialihkan ke www'
if mark in s:
    print('sudah ada, lewati'); raise SystemExit
anchor="\thandle {\n\t\treverse_proxy appgo-app:8000\n\t}\n}"
i=s.find(anchor)
assert i>0, 'anchor tidak ketemu'
blok=("\t"+mark+"\n"
"\t@kartuapi path_regexp kartuapi (?i)^/(techceoex\\.id|techexceo\\.id|wa)/?$\n"
"\tredir @kartuapi https://www.yahllaachat.my.id/techceoex.id 301\n\n")
s=s[:i]+blok+s[i:]
# tulis di tempat (inode tetap)
open(p,'r+').write(s) if False else None
with open(p,'w') as f: f.write(s)
print('disisipkan')
PY
docker exec appgo-caddy-1 caddy validate --config /etc/caddy/Caddyfile 2>&1 | tail -1
docker restart appgo-caddy-1 >/dev/null
sleep 6
for u in https://api.yahllaachat.my.id/techceoex.id https://api.yahllaachat.my.id/wa https://www.yahllaachat.my.id/techceoex.id https://api.yahllaachat.my.id/api/health; do
  printf '%s -> ' "$u"; curl -s -o /dev/null -w '%{http_code} %{redirect_url}\n' "$u"
done
