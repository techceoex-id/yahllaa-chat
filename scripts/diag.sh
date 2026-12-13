#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "A_entity=$(docker exec "$C" sh -c 'grep -n "function payload" -A40 Modules/LuckyCashback/Entities/LuckyCashbackRound.php | head -45 | cut -c1-160' | tr "\n" "|")"
echo "B_sheet=$(docker exec "$C" sh -c 'grep -rn "sheet\|banner\|s_image\|avatar" Modules/LuckyCashback --include=*.php | head -8 | cut -c1-150' | tr "\n" "|")"
echo "DIAG_SELESAI"
