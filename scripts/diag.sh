#!/usr/bin/env bash
set -u
d=/opt/server/unduh
# 1) updater di app menunjuk APK universal
python3 - "$d/version.json" <<'PY'
import json,sys,os
p=sys.argv[1]
try: data=json.load(open(p))
except Exception: data={}
data['url']='https://api.yahllaachat.my.id/unduh/yahllaa-chat-universal.apk'
json.dump(data,open(p,'w'))
print('A_version_json:', json.dumps(data))
PY
# 2) halaman: universal jadi tombol utama
python3 - "$d/index.html" <<'PY'
import sys,re
p=sys.argv[1]; h=open(p).read()
h=h.replace('<a class="b" href="yahllaa-chat-arm64.apk">Unduh APK 64-bit (disarankan)</a>',
            '<a class="b" href="yahllaa-chat-universal.apk">Unduh APK (semua HP)</a>')
h=h.replace('<a class="b s" href="yahllaa-chat-armv7.apk">Unduh APK 32-bit</a>',
            '<a class="b s" href="yahllaa-chat-arm64.apk">APK 64-bit saja (ukuran lebih kecil)</a>')
h=h.replace('<a class="b s" href="yahllaa-chat-universal.apk">Unduh APK universal</a>',
            '<a class="b s" href="yahllaa-chat-armv7.apk">APK 32-bit saja</a>')
open(p,'w').write(h)
print('B_halaman_utama:', 'yahllaa-chat-universal.apk' in h.split('</h1>')[1][:600])
PY
chmod 644 "$d/version.json" "$d/index.html" 2>/dev/null || true
echo "C_cek_url: $(grep -o 'yahllaa-chat-universal.apk' "$d/version.json" | head -1)"
echo "D_tombol:"; grep -o '<a class="b[^"]*" href="[^"]*">[^<]*' "$d/index.html" | head -3
echo "DIAG_SELESAI"
