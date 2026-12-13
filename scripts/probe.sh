#!/bin/sh
echo "A_pemanggil=$(grep -rn "announceCashbackRound" Modules app 2>/dev/null | grep -v "public static" | head -4 | cut -c1-130 | tr "\n" "|")"
F=$(grep -rln "announceCashbackRound" Modules 2>/dev/null | grep -v RoomLuckyRegistration | head -1)
echo "B_berkas=$F"
echo "C_panggil=$(grep -n "announceCashbackRound" -B18 -A6 "$F" 2>/dev/null | cut -c1-140 | tr "\n" "|")"
