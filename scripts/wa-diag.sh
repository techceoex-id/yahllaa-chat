#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== kode announce =="
docker exec $C sh -lc "sed -n '250,280p' /app/Modules/LuckyCashback/Services/LuckyCashbackRoundService.php | cut -c1-150" 2>&1
echo "== log announce =="
docker exec $C sh -lc "grep -h 'announcement failed' /app/storage/logs/laravel-2026-12-1*.log 2>/dev/null | tail -2 | cut -c1-320" 2>&1
