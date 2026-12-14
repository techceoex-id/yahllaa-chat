#!/usr/bin/env bash
set -u
URL="${WA_CODE_URL:?url kosong}"
C=appgo-appgo-app-1; D=/app
curl -fsSL "$URL" -o /tmp/wa_route.php || { echo "gagal unduh kode"; exit 1; }
echo "bytes: $(wc -c < /tmp/wa_route.php)"
docker cp /tmp/wa_route.php "$C:$D/routes/whatsapp.php.new"
if docker exec "$C" php -l "$D/routes/whatsapp.php.new" 2>&1 | tail -1; then
  docker exec "$C" sh -lc "mv -f '$D/routes/whatsapp.php.new' '$D/routes/whatsapp.php'; : > '$D/storage/logs/wa-debug.log'; chmod 666 '$D/storage/logs/wa-debug.log'"
  echo "kode terpasang"
else
  docker exec "$C" sh -lc "rm -f '$D/routes/whatsapp.php.new'"; echo "sintaks salah"; exit 1
fi
docker exec -w "$D" "$C" php artisan route:clear >/dev/null 2>&1
docker exec -w "$D" "$C" php artisan config:clear >/dev/null 2>&1
docker exec -w "$D" "$C" php artisan octane:reload 2>&1 | tail -1
sleep 8
echo "== post uji =="
BODY='{"object":"whatsapp_business_account","entry":[{"id":"2381399589371298","changes":[{"field":"messages","value":{"messaging_product":"whatsapp","metadata":{"display_phone_number":"6283182211078","phone_number_id":"1584147618106688"},"contacts":[{"profile":{"name":"Uji Auto"},"wa_id":"6285282656572"}],"messages":[{"from":"6285282656572","id":"wamid.UJI-DBG-'$(date +%s)'","timestamp":"1797277500","type":"text","text":{"body":"Halo, siapa pemilik aplikasi Yahllaa Chat? Satu kalimat."}}]}}]}]}'
code=$(curl -s -o /tmp/r.txt -w "%{http_code}" -m 90 -X POST https://api.yahllaachat.my.id/api/webhook/whatsapp -H "Content-Type: application/json" -d "$BODY")
echo "http=$code body=$(head -c 60 /tmp/r.txt)"
sleep 3
echo "== wa-debug.log =="
docker exec "$C" sh -lc "tail -n 12 '$D/storage/logs/wa-debug.log' 2>/dev/null | cut -c1-300"
