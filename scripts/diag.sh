#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
echo "A_statuses=$(docker exec "$C" sh -c 'cat /app/storage/app/modules_statuses.json 2>/dev/null | tr -d "\n " ' | cut -c1-400)"
echo "B_akar=$(docker exec "$C" sh -c 'cat /app/modules_statuses.json 2>/dev/null | tr -d "\n " ' | cut -c1-400)"
echo "C_log=$(docker exec "$C" sh -c 'grep -iE "signature|voice_rooms|VoiceRooms" /app/storage/logs/laravel.log 2>/dev/null | tail -3 | tr "\n" "|"' | cut -c1-400)"
echo "D_ada_folder=$(docker exec "$C" sh -c 'ls /app/Modules | grep -i voice | tr "\n" " "')"
echo "DIAG_SELESAI"
