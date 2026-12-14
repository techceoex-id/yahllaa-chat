#!/usr/bin/env bash
set -u
PHP=appgo-appgo-app-1
L=/app/storage/logs/laravel-$(date -u +%Y-%m-%d).log
echo "== set log debug =="
docker exec "$PHP" sh -lc "grep -q '^LOG_LEVEL=' /app/.env && sed -i 's/^LOG_LEVEL=.*/LOG_LEVEL=debug/' /app/.env || echo 'LOG_LEVEL=debug' >> /app/.env; grep '^LOG_LEVEL=' /app/.env"
docker exec -w /app "$PHP" php artisan config:clear >/dev/null 2>&1; echo "config_cleared"
echo "== reload octane =="
docker exec -w /app "$PHP" php artisan octane:reload 2>&1 | tail -2
sleep 6
echo "== post sintetis =="
BODY='{"object":"whatsapp_business_account","entry":[{"id":"2381399589371298","changes":[{"field":"messages","value":{"messaging_product":"whatsapp","metadata":{"display_phone_number":"6283182211078","phone_number_id":"1584147618106688"},"contacts":[{"profile":{"name":"Tes Auto"},"wa_id":"6285282656572"}],"messages":[{"from":"6285282656572","id":"wamid.UJI-OCTANE-1","timestamp":"1797277300","type":"text","text":{"body":"Halo, ini uji auto-reply. Sebutkan nama pemilik aplikasi dalam satu kalimat."}}]}}]}]}'
code=$(curl -s -o /tmp/r.txt -w "%{http_code}" -m 90 -X POST https://api.yahllaachat.my.id/api/webhook/whatsapp -H "Content-Type: application/json" -d "$BODY")
echo "http=$code body=$(head -c 60 /tmp/r.txt)"
sleep 3
echo "== log hasil =="
docker exec "$PHP" sh -lc "grep -E 'wa_webhook|wa_ai|wa_kirim|wa_msg' $L 2>/dev/null | tail -6 | cut -c1-240"
