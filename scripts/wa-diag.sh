#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1; D=/app
echo "== route fruit/game =="
docker exec -w $D $C php artisan route:list 2>/dev/null | grep -iE "fruit|game|crazy" | head -20
echo "== throttle di file game =="
docker exec $C sh -lc "grep -rn 'throttle' /app/routes /app/Modules 2>/dev/null | grep -iE 'fruit|game|crazy|api' | head -20"
echo "== limit umum =="
docker exec $C sh -lc "grep -rn 'RateLimiter::for' /app/app/Providers /app/Modules 2>/dev/null | head -10"
echo "== 429 di log hari ini =="
docker exec $C sh -lc "grep -c '429' /app/storage/logs/laravel-2026-12-15.log 2>/dev/null; grep -o 'Too Many Attempts' /app/storage/logs/laravel-2026-12-15.log 2>/dev/null | wc -l"
echo "== caddy rate limit =="
grep -riE "rate_limit|limit_req|ratelimit" /opt/server/Caddyfile /opt/server/*.caddy 2>/dev/null | head -10
