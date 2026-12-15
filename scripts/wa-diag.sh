#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== broadcast di modul =="
docker exec $C sh -lc "grep -rn 'broadcast\|toOthers\|except\|sender_id' /app/Modules/LuckyCashback --include='*.php' | head -14" 2>&1
echo "== balasan kirim =="
docker exec $C sh -lc "grep -rn 'return response' /app/Modules/LuckyCashback/Http/Controllers --include='*.php' | head -10" 2>&1
