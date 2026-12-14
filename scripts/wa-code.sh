#!/usr/bin/env bash
set -u
URL="${WA_CODE_URL:?url kosong}"
C=appgo-appgo-app-1; D=/app
echo "== kondisi file sekarang =="
docker exec "$C" sh -lc "grep -c 'function wa_dbg' $D/routes/whatsapp.php; docker_ok=1; grep -n 'function wa_ai_session$' $D/routes/whatsapp.php | head -3"
curl -fsSL "$URL" -o /tmp/wa_route.php || { echo "gagal unduh kode"; exit 1; }
echo "bytes: $(wc -c < /tmp/wa_route.php)"
docker cp /tmp/wa_route.php "$C:$D/routes/whatsapp.php.new"
if docker exec "$C" php -l "$D/routes/whatsapp.php.new" > /tmp/lint.txt 2>&1; then
  cat /tmp/lint.txt | tail -1
  docker exec "$C" sh -lc "mv -f '$D/routes/whatsapp.php.new' '$D/routes/whatsapp.php'; : > '$D/storage/logs/wa-debug.log'; chmod 666 '$D/storage/logs/wa-debug.log'"
  echo "kode terpasang"
else
  tail -2 /tmp/lint.txt; docker exec "$C" sh -lc "rm -f '$D/routes/whatsapp.php.new'"; echo "sintaks salah, dibatalkan"; exit 1
fi
docker exec -w "$D" "$C" php artisan route:clear >/dev/null 2>&1
docker exec -w "$D" "$C" php artisan config:clear >/dev/null 2>&1
docker exec -w "$D" "$C" php artisan octane:reload 2>&1 | tail -1
sleep 8
echo "== post uji =="
BODY='{"object":"whatsapp_business_account","entry":[{"id":"2381399589371298","changes":[{"field":"messages","value":{"messaging_product":"whatsapp","metadata":{"display_phone_number":"6283182211078","phone_number_id":"1584147618106688"},"contacts":[{"profile":{"name":"Uji Auto"},"wa_id":"6285282656572"}],"messages":[{"from":"6285282656572","id":"wamid.UJI-FIX-'$(date +%s)'","timestamp":"1797277600","type":"text","text":{"body":"Halo, siapa pemilik aplikasi Yahllaa Chat? Satu kalimat."}}]}}]}]}'
code=$(curl -s -o /tmp/r.txt -w "%{http_code}" -m 90 -X POST https://api.yahllaachat.my.id/api/webhook/whatsapp -H "Content-Type: application/json" -d "$BODY")
echo "http=$code body=$(head -c 60 /tmp/r.txt)"
sleep 3
echo "== wa-debug.log =="
docker exec "$C" sh -lc "tail -n 12 '$D/storage/logs/wa-debug.log' 2>/dev/null | cut -c1-300"
