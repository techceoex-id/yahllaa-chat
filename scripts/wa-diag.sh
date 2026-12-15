#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== sendToStream =="
docker exec $C sh -lc "grep -rn -A14 'function sendToStream' /app/Modules/VoiceRooms/Support/RoomData.php | cut -c1-150" 2>&1
