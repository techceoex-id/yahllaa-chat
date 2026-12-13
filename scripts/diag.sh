#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "A_event=$(docker exec "$C" sh -c 'grep -rln "ShouldBroadcast\|broadcast(" Modules/Gifts Modules/VoiceRooms --include=*.php | head -10 | tr "\n" " "')"
echo "B_sheet=$(docker exec "$C" sh -c 'grep -rn "sheet\|banner" Modules/VoiceRooms/Gifts/Lucky/RoomLuckyRegistration.php | head -8 | cut -c1-150')"
echo "C_reg=$(docker exec "$C" sh -c 'cat Modules/VoiceRooms/Gifts/Lucky/RoomLuckyRegistration.php' | head -60 | sed "s/^/C: /" | cut -c1-160)"
echo "DIAG_SELESAI"
