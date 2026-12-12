#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" sh -c 'echo "HASIL pesan room dari modul lucky:"; grep -rn "announce\|wire\|broadcast\|realtime\|publish" /app/Modules/LuckyCashback --include=*.php | grep -v Tests | cut -c1-190 | head -20'
echo "DIAG_SELESAI"
