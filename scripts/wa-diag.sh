#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== folder greedy =="
docker exec $C sh -c 'ls -la /app/public/mini-game/greedy | head -20; echo ---; ls /app/public/mini-game/'
echo "== route mini-game =="
docker exec $C php artisan route:list --path=mini-game 2>/dev/null | head -30
echo "== log error greedy/bet (hari ini) =="
docker exec $C sh -c 'grep -hiE "greedy|mini-game|bet" /app/storage/logs/laravel-2026-12-16.log 2>/dev/null | grep -iE "error|exception|fail" | tail -12 | cut -c1-320'
