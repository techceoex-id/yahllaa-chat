#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
timeout 180 docker exec -e FEATURE_LOCAL_SIGNING_KEY=/var/local/keys/local-signing.key "$C" php artisan feature:catalogue voice_rooms --sign-local 2>&1 | tail -4
timeout 120 docker exec "$C" php artisan feature:cache --no-interaction < /dev/null 2>&1 | tail -2
echo "== disabled =="
docker exec $C php artisan module:list 2>/dev/null | grep -E "Disabled" | head -6 || echo "tidak ada yang disabled"
echo "== enabled count =="
docker exec $C php artisan module:list 2>/dev/null | grep -cE "Enabled"
timeout 90 docker exec "$C" php artisan octane:reload < /dev/null >/dev/null 2>&1 || true
echo "== cek api =="
curl -s -o /dev/null -w "special-ids: %{http_code}\n" https://api.yahllaachat.my.id/api/v2/special-ids
