#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== announce block =="
docker exec $C sh -lc "grep -n -A26 'lucky_cashback.announce' /app/Modules/VoiceRooms/Gifts/Lucky/RoomLuckyRegistration.php | cut -c1-160" 2>&1
