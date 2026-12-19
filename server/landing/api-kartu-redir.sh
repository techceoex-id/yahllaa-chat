#!/bin/sh
# Host api tidak lagi menyajikan kartu, toko, dan halaman unduh: semuanya
# dialihkan 301 ke www. /unduh/version.json dan berkas APK tetap menjawab di api
# supaya update otomatis APK lama tidak mati. Aman diulang.
set -e
F=/opt/server/Caddyfile
cp -a "$F" "$F.bak-redir-$(date +%s)"
python3 - <<'PY'
p='/opt/server/Caddyfile'
s=open(p).read()
mark='# api: kartu/toko/halaman unduh dialihkan ke www'
if mark in s:
    print('sudah ada, lewati'); raise SystemExit
# 1) alihkan halaman /unduh/ (hanya halaman, bukan version.json/apk)
old="    redir /unduh /unduh/ 308\n"
assert old in s, 'baris redir /unduh tidak ketemu'
baru=("\t"+mark+"\n"
"\t@kartuapi path_regexp kartuapi (?i)^/(techceoex\\.id|techexceo\\.id|wa)/?$\n"
"\tredir @kartuapi https://www.yahllaachat.my.id/techceoex.id 301\n"
"\t@tokoapi path /Shop /Shop/ /shop /shop/ /unduh/toko /unduh/toko/ /unduh/toko/*\n"
"\tredir @tokoapi https://www.yahllaachat.my.id/Shop 301\n"
"\t@halamanapi path /unduh /unduh/\n"
"\tredir @halamanapi https://www.yahllaachat.my.id/download/ 301\n\n")
i=s.find(old)
s=s[:i]+baru+s[i+len(old):]
with open(p,'w') as f: f.write(s)
print('disisipkan')
PY
# version.json: URL APK ke www (app lama tetap bisa baca versi di api)
V=/opt/server/unduh/version.json
if [ -f "$V" ]; then
  cp -a "$V" "$V.bak"
  sed -i 's#https://api.yahllaachat.my.id/unduh/#https://www.yahllaachat.my.id/unduh/#' "$V"
fi
docker exec appgo-caddy-1 caddy validate --config /etc/caddy/Caddyfile 2>&1 | tail -1
docker restart appgo-caddy-1 >/dev/null
sleep 6
for u in api.yahllaachat.my.id/techceoex.id api.yahllaachat.my.id/wa api.yahllaachat.my.id/Shop api.yahllaachat.my.id/unduh/ api.yahllaachat.my.id/unduh/toko/ api.yahllaachat.my.id/unduh/version.json api.yahllaachat.my.id/unduh/yahllaa-chat-universal.apk www.yahllaachat.my.id/techceoex.id www.yahllaachat.my.id/Shop api.yahllaachat.my.id/api/health; do
  printf '%s -> ' "$u"; curl -s -o /dev/null -m 20 -I -w '%{http_code} %{redirect_url}\n' "https://$u"
done
curl -s https://api.yahllaachat.my.id/unduh/version.json; echo
