#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" sh -c 'echo "HASIL payload ronde:"; grep -rn "\"sender\"\|'"'"'sender'"'"'" /app/Modules/LuckyCashback --include=*.php | grep -v Tests | cut -c1-180 | head -8'
echo "DIAG_SELESAI"
