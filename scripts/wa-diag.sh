#!/usr/bin/env bash
set -u
PHP=appgo-appgo-app-1
echo "== env container =="; docker exec "$PHP" sh -lc "env | grep -iE 'LOG_LEVEL|APP_ENV|CACHE|OCTANE|CONFIG' | sort"
echo "== bootstrap cache =="; docker exec "$PHP" sh -lc "ls -la /app/bootstrap/cache/ | head"
echo "== octane =="; docker exec -w /app "$PHP" php artisan octane:status 2>&1 | tail -3
echo "== proses =="; docker exec "$PHP" sh -lc "ps aux | grep -E 'php-fpm|octane|swoole|frankenphp' | grep -v grep | head -5 | cut -c1-140"
echo "== env() di tinker =="; docker exec -w /app "$PHP" php artisan tinker --execute='dump(config("logging.channels.daily.level"), env("AI_CHAT_URL"), strlen((string) env("AI_AUTH_KEY")), strlen((string) env("WHATSAPP_TOKEN")));' 2>&1 | tail -6
echo "== caddy upstream =="; docker exec appgo-caddy-1 sh -lc "grep -rn 'api.yahllaachat' /etc/caddy/ 2>/dev/null | head -5" 
