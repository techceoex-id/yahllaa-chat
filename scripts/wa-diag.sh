#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== RoomLuckyRegistration =="
docker exec $C sh -lc "cat /app/Modules/VoiceRooms/Gifts/Lucky/RoomLuckyRegistration.php | cut -c1-150" 2>&1
