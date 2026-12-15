#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== pendengar LuckyCashbackRoundPlayed =="
docker exec $C sh -lc 'grep -rln "LuckyCashbackRoundPlayed" /app/Modules /app/app 2>/dev/null | head'
echo "== listener di VoiceRooms =="
docker exec $C sh -lc 'f=$(grep -rl "LuckyCashbackRoundPlayed" /app/Modules/VoiceRooms 2>/dev/null | head -1); echo $f; [ -n "$f" ] && sed -n 1,120p $f'
