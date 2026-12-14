#!/usr/bin/env bash
set -u
PHP=appgo-appgo-app-1
echo "== log level =="; docker exec "$PHP" sh -lc "grep -E '^(LOG_LEVEL|LOG_CHANNEL|APP_DEBUG|APP_ENV)=' /app/.env"
echo "== kode webhook =="; docker exec "$PHP" sh -lc "grep -c 'wa_ai_reply' /app/routes/whatsapp.php; grep -c 'Cache::add' /app/routes/whatsapp.php"
echo "== route =="; docker exec -w /app "$PHP" php artisan route:list 2>/dev/null | grep -i whatsapp
echo "== log laravel terakhir =="; docker exec "$PHP" sh -lc "ls -la /app/storage/logs/ | tail -5; tail -n 20 /app/storage/logs/laravel.log 2>/dev/null | cut -c1-200"
echo "== log web-ai =="; docker logs --tail 15 web-ai 2>&1 | cut -c1-200
echo "== jam server =="; date -u; docker exec "$PHP" sh -lc "date -u; php -r 'echo date(\"c\").PHP_EOL;'"
