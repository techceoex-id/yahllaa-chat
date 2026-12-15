#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== method =="
docker exec $C sh -lc "sed -n '52,100p' /app/Modules/VoiceRooms/Gifts/Lucky/RoomLuckyRegistration.php | cut -c1-170" 2>&1
