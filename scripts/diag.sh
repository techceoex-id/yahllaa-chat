#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
KEY=/var/local/keys/local-signing.key
echo "A_help=$(docker exec "$C" php artisan feature:catalogue --help 2>&1 | grep -iE "sign-local|local-key|usage" | head -4 | tr "\n" "|" | cut -c1-260)"
for m in voice_rooms mall; do
  out=$(docker exec -e FEATURE_LOCAL_SIGNING_KEY=$KEY "$C" php artisan feature:catalogue "$m" --sign-local 2>&1 | tail -3 | tr "\n" "|")
  echo "B_sign_$m=$out"
done
docker exec "$C" php artisan feature:clear >/dev/null 2>&1
docker exec "$C" php artisan feature:cache 2>&1 | tail -1 | sed 's/^/C_cache: /'
docker exec "$C" php artisan cache:clear >/dev/null 2>&1
docker exec "$C" php artisan config:clear >/dev/null 2>&1
echo "D_route_vr=$(docker exec "$C" php artisan route:list --json 2>/dev/null | grep -c "VoiceRooms")"
echo "E_route_mall=$(docker exec "$C" php artisan route:list --json 2>/dev/null | grep -c "Mall")"
echo "DIAG_SELESAI"
