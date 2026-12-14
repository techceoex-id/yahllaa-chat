#!/usr/bin/env bash
set -u
PHP=appgo-appgo-app-1
T=$(docker exec "$PHP" sh -lc "grep ^WHATSAPP_TOKEN= /app/.env | cut -d= -f2-" | tr -d '\r\n')
B="https://graph.facebook.com/v21.0"
echo "== nomor =="
curl -s -m 25 "$B/1584147618106688?fields=verified_name,display_phone_number,status,name_status,quality_rating,messaging_limit_tier,platform_type,is_official_business_account,account_mode&access_token=$T" | head -c 600; echo
echo "== WABA =="
curl -s -m 25 "$B/2381399589371298?fields=name,account_review_status,business_verification_status,ownership_type,timezone_id,currency&access_token=$T" | head -c 400; echo
echo "== coba baca username =="
curl -s -m 25 "$B/2381399589371298?fields=username,business_username&access_token=$T" | head -c 300; echo
echo "== coba endpoint username =="
curl -s -m 25 "$B/2381399589371298/username?access_token=$T" | head -c 300; echo
echo "== tier lewat edge =="
curl -s -m 25 "$B/2381399589371298/phone_numbers?fields=display_phone_number,messaging_limit_tier,quality_rating&access_token=$T" | head -c 500; echo
