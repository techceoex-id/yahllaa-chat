#!/usr/bin/env bash
set -u
PHP=appgo-appgo-app-1
L=/app/storage/logs/laravel-$(date -u +%Y-%m-%d).log
echo "== grep wa di log hari ini =="
docker exec "$PHP" sh -lc "grep -E 'wa_webhook|wa_ai|wa_kirim|wa_msg' $L 2>/dev/null | tail -6 | cut -c1-260"
echo "== 5 baris log terakhir =="
docker exec "$PHP" sh -lc "tail -n 5 $L 2>/dev/null | cut -c1-200"
echo "== subscribed apps WABA =="
T=$(docker exec "$PHP" sh -lc "grep ^WHATSAPP_TOKEN= /app/.env | cut -d= -f2-" | tr -d '\r\n')
curl -s -m 25 "https://graph.facebook.com/v21.0/2381399589371298/subscribed_apps?access_token=$T" | head -c 400
echo
echo "== webhook fields app =="
curl -s -m 25 "https://graph.facebook.com/v21.0/2319974955230224/subscriptions?access_token=$T" | head -c 500
echo
