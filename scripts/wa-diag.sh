#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== call site penuh =="
docker exec $C sh -lc "sed -n '53,72p' /app/Modules/VoiceRooms/Gifts/Lucky/RoomLuckyRegistration.php" 2>&1
echo "== signature RoomData =="
docker exec $C sh -lc "sed -n '60,75p' /app/Modules/VoiceRooms/Support/RoomData.php" 2>&1
