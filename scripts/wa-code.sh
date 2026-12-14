#!/usr/bin/env bash
set -u
URL="${WA_CODE_URL:?url kosong}"
IMG="https://media.base44.com/images/public/6b1961a3ffab4accfbef938d/5cc435e2f04cd60dde224d7fcdf8a8da_wa_welcome.jpg"
C=appgo-appgo-app-1; D=/app
curl -fsSL "$URL" -o /tmp/wa_route.php || { echo "gagal unduh kode"; exit 1; }
docker cp /tmp/wa_route.php "$C:$D/routes/whatsapp.php.new"
if docker exec "$C" php -l "$D/routes/whatsapp.php.new" > /tmp/lint.txt 2>&1; then
  tail -1 /tmp/lint.txt
  docker exec "$C" sh -lc "mv -f '$D/routes/whatsapp.php.new' '$D/routes/whatsapp.php'"
  echo "kode terpasang"
else
  tail -2 /tmp/lint.txt; docker exec "$C" sh -lc "rm -f '$D/routes/whatsapp.php.new'"; echo "sintaks salah, dibatalkan"; exit 1
fi
docker exec -e IMG="$IMG" "$C" sh -c 'F=/app/.env; if grep -q "^WA_ROOM_IMAGE=" $F; then sed -i "s|^WA_ROOM_IMAGE=.*|WA_ROOM_IMAGE=$IMG|" $F; else printf "WA_ROOM_IMAGE=%s\n" "$IMG" >> $F; fi; grep -c "^WA_ROOM_IMAGE=" $F'
docker exec -w "$D" "$C" php artisan route:clear >/dev/null 2>&1
docker exec -w "$D" "$C" php artisan config:clear >/dev/null 2>&1
docker exec -w "$D" "$C" php artisan octane:reload 2>&1 | tail -1
sleep 8
echo "== post uji (nomor baru, pesan pertama) =="
: > "$D/storage/logs/wa-debug.log" 2>/dev/null; docker exec "$C" sh -lc ": > $D/storage/logs/wa-debug.log"
BODY='{"object":"whatsapp_business_account","entry":[{"id":"2381399589371298","changes":[{"field":"messages","value":{"messaging_product":"whatsapp","metadata":{"display_phone_number":"6283182211078","phone_number_id":"1584147618106688"},"contacts":[{"profile":{"name":"Uji Gambar"},"wa_id":"6285282656572"}],"messages":[{"from":"6285282656572","id":"wamid.UJI-IMG-'$(date +%s)'","timestamp":"1797278100","type":"text","text":{"body":"Halo, apa itu Yahllaa Chat?"}}]}}]}]}'
docker exec -w "$D" "$C" php artisan tinker --execute='Cache::forget("wa_hello_6285282656572");' >/dev/null 2>&1
code=$(curl -s -o /tmp/r.txt -w "%{http_code}" -m 90 -X POST https://api.yahllaachat.my.id/api/webhook/whatsapp -H "Content-Type: application/json" -d "$BODY")
echo "http=$code"
sleep 4
docker exec "$C" sh -lc "grep -E 'pesan id|ai=|gambar=|kirim=' $D/storage/logs/wa-debug.log | tail -6 | cut -c1-260"
