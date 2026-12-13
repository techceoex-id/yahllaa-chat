#!/bin/sh
echo "A_awal=$(sed -n '1,32p' Modules/VoiceRooms/Gifts/Lucky/RoomLuckyRegistration.php | cut -c1-120 | tr "\n" "|")"
echo "B_pemanggil=$(grep -rn "lucky_cashback.announce\|announce" Modules/LuckyCashback 2>/dev/null | head -8 | cut -c1-130 | tr "\n" "|")"
