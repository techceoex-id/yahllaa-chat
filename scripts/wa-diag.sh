#!/usr/bin/env bash
set -u
PHP=appgo-appgo-app-1
L=/app/storage/logs/laravel-$(date -u +%Y-%m-%d).log
echo "== uji log =="
docker exec -w /app "$PHP" php artisan tinker --execute='\Log::info("TESLOG_MARKER");' >/dev/null 2>&1
docker exec "$PHP" sh -lc "grep -c TESLOG_MARKER $L 2>/dev/null"
echo "== log level config =="
docker exec -w /app "$PHP" php artisan tinker --execute='dump(config("logging.default"), config("logging.channels.daily.level"), config("logging.channels.single.level"));' 2>&1 | tail -4
echo "== post sintetis ke webhook =="
BODY='{"object":"whatsapp_business_account","entry":[{"id":"2381399589371298","changes":[{"field":"messages","value":{"messaging_product":"whatsapp","metadata":{"display_phone_number":"6283182211078","phone_number_id":"1584147618106688"},"contacts":[{"profile":{"name":"Tes"},"wa_id":"6285282656572"}],"messages":[{"from":"6285282656572","id":"wamid.MARKER-XYZ-9","timestamp":"1797277000","type":"text","text":{"body":"Tes otomatis MARKERXYZ, siapa pemilik aplikasi? satu kalimat."}}]}}]}]}'
code=$(curl -s -o /tmp/r.txt -w "%{http_code}" -m 60 -X POST https://api.yahllaachat.my.id/api/webhook/whatsapp -H "Content-Type: application/json" -d "$BODY")
echo "http=$code body=$(head -c 80 /tmp/r.txt)"
echo "== log setelah post =="
docker exec "$PHP" sh -lc "grep -E 'wa_webhook|MARKER|wa_ai|wa_kirim' $L 2>/dev/null | tail -5 | cut -c1-220"
