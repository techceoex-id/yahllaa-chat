#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== penerima announce.room =="
docker exec $C sh -lc 'grep -rn "lucky_cashback.announce" /app/Modules /app/app --include=*.php --include=*.json 2>/dev/null | grep -v "LuckyCashback/Services" | head -8'
F=$(docker exec $C sh -lc 'grep -rl "lucky_cashback.announce" /app/Modules/VoiceRooms --include=*.php 2>/dev/null | head -1')
echo "file: $F"
[ -n "$F" ] && docker exec $C sh -lc "grep -n 'function \|sendToStream\|FromUserId\|sender\|delay\|dispatch\|queue' $F | head -40"
