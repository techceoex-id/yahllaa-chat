#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== cek tests Mall =="
docker exec $C sh -lc 'ls /app/Modules/Mall/Tests 2>/dev/null | head -5'
echo "== sign mall =="
docker exec -e FEATURE_LOCAL_SIGNING_KEY=/var/local/keys/local-signing.key $C php artisan feature:catalogue mall --sign-local 2>&1 | tail -4
echo "== nyalakan Events =="
docker exec $C php artisan module:enable Events 2>&1 | tail -2
echo "== cache =="
docker exec $C php artisan feature:clear 2>&1 | tail -1
docker exec $C php artisan feature:cache 2>&1 | tail -1
docker exec $C php artisan cache:clear 2>&1 | tail -1
docker exec $C php artisan octane:reload 2>&1 | tail -1
echo "== modul =="
docker exec $C php artisan module:list 2>&1 | grep -E "Disabled|Mall|Events|VoiceRooms"
