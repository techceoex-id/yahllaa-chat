#!/usr/bin/env bash
# Runs on the App Go server. Copies the freshly built APKs into the public
# download folder, refreshes version.json for the in-app updater, and writes the
# whole /unduh page from scratch. The old version patched the page with sed and
# rewrote every <p> on it, which turned the version list into nonsense.
set -euo pipefail
MODE="${MODE:-publish}"          # publish = APK + halaman, page = halaman saja
d=/opt/server/unduh
mkdir -p "$d"

if [ "$MODE" = "publish" ]; then
  BUILD="${BUILD:?BUILD kosong}"
  TGL="${TGL:?TGL kosong}"
  VERSI="${VERSI:-}"
  mv /tmp/unduh-arm64.apk "$d/yahllaa-chat-arm64.apk"
  mv /tmp/unduh-armv7.apk "$d/yahllaa-chat-armv7.apk"
  mv /tmp/unduh-universal.apk "$d/yahllaa-chat-universal.apk"
  chmod 644 "$d"/*.apk
  printf '%s\n' "{\"build\": ${BUILD}, \"version\": \"${VERSI}\", \"url\": \"https://api.yahllaachat.my.id/unduh/yahllaa-chat-universal.apk\", \"notes\": \"Versi ${VERSI} build ${BUILD}.\"}" > "$d/version.json"
  printf '%s|%s|%s\n' "$BUILD" "$VERSI" "$TGL" >> "$d/riwayat.txt"

  # Notifikasi resmi di chat untuk setiap update aplikasi (tidak menggagalkan publish bila DB tidak tersedia).
  if docker inspect appgo-mysql-1 >/dev/null 2>&1; then
    TITLE="New update app"
    CONTENT="Versi ${VERSI:-$BUILD} (build ${BUILD}) sudah tersedia. Ketuk Update untuk mengunduh dan memasang aplikasi terbaru."
    URL="https://api.yahllaachat.my.id/unduh/yahllaa-chat-universal.apk"
    IMG="https://api.yahllaachat.my.id/unduh/logo.png"
    cat > /tmp/update_notif.sql <<SQL
INSERT INTO official_messages (title, title_ar, content, img, url, user_id, type, kind, data, created_at, updated_at)
VALUES ('$TITLE', '$TITLE', '$CONTENT', '$IMG', '$URL', 0, 1, 'official.app_update',
'{"title":"$TITLE","content":"$CONTENT","body":"$CONTENT","img":"$IMG","url":"$URL","button_label":"Update","action":"update"}',
NOW(), NOW());
SQL
    docker exec -i appgo-mysql-1 sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD" app_go' < /tmp/update_notif.sql 2>/dev/null || true
    rm -f /tmp/update_notif.sql
  fi
else
  BUILD=$(sed -n 's/.*"build": *\([0-9][0-9]*\).*/\1/p' "$d/version.json" 2>/dev/null | head -1 || true)
  VERSI=$(sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' "$d/version.json" 2>/dev/null | head -1 || true)
  TGL=$(tail -1 "$d/riwayat.txt" 2>/dev/null | cut -d'|' -f3 || true)
fi
[ -n "${BUILD:-}" ] || BUILD=0
[ -n "${TGL:-}" ] || TGL="-"
# Tanggal tidak diketahui (mode halaman tanpa riwayat): barisnya tidak ditampilkan.
if [ "$TGL" = "-" ]; then tgl_html=""; else tgl_html="<p class=\"t\">${TGL}</p>"; fi

# Versi terakhir, terbaru di atas, paling banyak lima.
sebelum=""
if [ -s "$d/riwayat.txt" ]; then
  tail -n 5 "$d/riwayat.txt" | tac | tail -n +2 | while IFS='|' read -r b v t; do
    [ -n "$b" ] || continue
    if [ -n "$v" ]; then printf '<li>Versi %s &middot; build %s &middot; %s</li>\n' "$v" "$b" "$t"
    else printf '<li>Build %s &middot; %s</li>\n' "$b" "$t"; fi
  done > "$d/.sebelum.tmp" || true
  sebelum=$(cat "$d/.sebelum.tmp" 2>/dev/null || true)
  rm -f "$d/.sebelum.tmp"
fi
[ -n "$sebelum" ] || sebelum='<li>Belum ada versi sebelumnya.</li>'

cat > "$d/index.html" <<HTML
<!doctype html>
<html lang="id">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Unduh Yahllaa Chat</title>
<style>
*{box-sizing:border-box}
body{margin:0;background:#0f131a;color:#e8edf6;font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif;display:flex;justify-content:center;padding:28px 16px 40px}
.c{width:100%;max-width:420px;text-align:center}
h1{font-size:26px;margin:14px 0 6px;letter-spacing:.3px}
.v{font-size:17px;font-weight:700;margin:2px 0;color:#fff}
.t{font-size:13px;color:#93a1b5;margin:2px 0 22px}
a.b{display:block;margin:10px 0;padding:15px 18px;border-radius:14px;background:linear-gradient(180deg,#ff5a8a,#e0245e);color:#fff;text-decoration:none;font-weight:700;font-size:16px;box-shadow:0 6px 16px rgba(224,36,94,.28)}
a.s{background:linear-gradient(180deg,#2b3446,#1e2532);box-shadow:0 6px 16px rgba(0,0,0,.3);font-weight:600}
.n{font-size:12px;color:#8b99ad;line-height:1.5;margin:18px 0 24px}
h2{font-size:13px;text-transform:uppercase;letter-spacing:.8px;color:#8b99ad;margin:0 0 8px;font-weight:700}
ul{list-style:none;padding:0;margin:0;font-size:13px;color:#aab6c8;line-height:1.9}
</style>
</head>
<body>
<div class="c">
<img src="logo.png" alt="Yahllaa Chat" width="92" height="92" style="border-radius:22px">
<h1>Yahllaa Chat</h1>
<p class="v">Versi ${VERSI:-$BUILD} &middot; build ${BUILD}</p>
${tgl_html}
<a class="b" href="yahllaa-chat-universal.apk">Unduh APK (semua HP)</a>
<a class="b s" href="yahllaa-chat-arm64.apk">APK 64-bit saja (ukuran lebih kecil)</a>
<a class="b s" href="yahllaa-chat-armv7.apk">APK 32-bit saja</a>
<p class="n">Pasang langsung di atas aplikasi lama. Akun dan data tidak hilang.</p>
<h2>Versi sebelumnya</h2>
<ul>
${sebelum}
</ul>
</div>
</body>
</html>
HTML
chmod 644 "$d/index.html"
ls -l "$d" | head -n 12
cat "$d/version.json"; echo
