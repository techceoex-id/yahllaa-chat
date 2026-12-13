#!/bin/sh
echo "A_payload=$(grep -n "function payload" -A28 Modules/LuckyCashback/Services/LuckyCashbackRoundService.php | cut -c1-110 | tr "\n" "|")"
echo "B_undian=$(grep -rn "drawn_multiplier\|drawMultiplier\|CashbackCurve" Modules/LuckyCashback/Services/LuckyCashbackRoundService.php | head -8 | cut -c1-130 | tr "\n" "|")"
echo "C_push=$(grep -n "function pushRoomData" -A22 Modules/VoiceRooms/Support/RoomData.php | cut -c1-110 | tr "\n" "|")"
