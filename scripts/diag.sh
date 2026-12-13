#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
docker exec "$C" sh -c 'sed -n "60,130p" Modules/VoiceRooms/Gifts/Lucky/RoomLuckyRegistration.php' | sed 's/^/A: /' | cut -c1-170
docker exec "$C" sh -c 'cat Modules/VoiceRooms/Gifts/Events/GiftBannerEvent.php' | sed 's/^/B: /' | cut -c1-160
echo "C_log=$(docker exec "$C" sh -c 'grep -iE "announce|lucky_cashback_round" storage/logs/laravel.log | tail -4' | cut -c1-200 | tr "\n" "|")"
echo "DIAG_SELESAI"
