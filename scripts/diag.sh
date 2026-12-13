#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "A_announce=$(docker exec "$C" sh -c 'grep -n "function announce" -A30 Modules/LuckyCashback/Services/LuckyCashbackRoundService.php | head -34 | cut -c1-160' | tr "\n" "|")"
echo "B_stream=$(docker exec "$C" sh -c 'sed -n "60,100p" Modules/VoiceRooms/Support/RoomData.php | cut -c1-150' | tr "\n" "|")"
echo "C_deliver=$(docker exec "$C" sh -c 'grep -n "function deliver" -A12 Modules/Vip/Support/VipBagItems.php | head -16 | cut -c1-150' | tr "\n" "|")"
echo "DIAG_SELESAI"
