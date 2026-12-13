#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "A_announce=$(docker exec "$C" sh -c 'grep -rn "announce" Modules/LuckyCashback --include=*.php | head -8 | cut -c1-170')"
echo "B_sendstream=$(docker exec "$C" sh -c 'grep -rn "function sendToStream" -A18 Modules/VoiceRooms/Support/RoomData.php | head -24 | cut -c1-150')"
echo "C_log=$(docker exec "$C" sh -c 'grep -iE "lucky|SendCustomCommand" storage/logs/laravel.log | tail -6' | cut -c1-230 | tr "\n" "|")"
echo "DIAG_SELESAI"
