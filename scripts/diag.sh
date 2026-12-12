#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" sh -c 'echo "HASIL bentuk payload ronde:"; grep -n "\"sender\"\|'"'"'sender'"'"'\|payload()\|function toPayload\|function payload" /app/Modules/LuckyCashback/Services/LuckyCashbackRoundService.php | cut -c1-170 | head -8; echo "--- isi sender ---"; grep -n "'"'"'sender'"'"' =>" -A 6 /app/Modules/LuckyCashback/Services/LuckyCashbackRoundService.php | cut -c1-170 | head -12'
echo "DIAG_SELESAI"
