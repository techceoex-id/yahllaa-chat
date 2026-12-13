#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "A_payload=$(docker exec "$C" sh -c 'grep -n "payload\s*=\|\\$payload\[" Modules/LuckyCashback/Services/LuckyCashbackRoundService.php | head -20 | cut -c1-150' | tr "\n" "|")"
echo "B_sender=$(docker exec "$C" sh -c 'grep -n "sender" -A14 Modules/LuckyCashback/Services/LuckyCashbackRoundService.php | sed -n "1,40p" | cut -c1-150' | tr "\n" "|")"
echo "DIAG_SELESAI"
