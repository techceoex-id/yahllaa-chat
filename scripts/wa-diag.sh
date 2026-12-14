#!/usr/bin/env bash
set -u
PHP=appgo-appgo-app-1
docker exec "$PHP" sh -lc "tail -n 400 /app/storage/logs/laravel.log 2>/dev/null | grep -E 'wa_webhook|wa_ai|wa_kirim|wa_msg' | tail -8 | cut -c1-260"
echo "== ai env =="
docker exec "$PHP" sh -lc "grep -E '^AI_(CHAT_URL|AUTH_KEY)=' /app/.env | sed -E 's/(AUTH_KEY=).*/\1<ada>/'"
echo "== tes guzzle dari php =="
docker exec "$PHP" sh -lc "php -r 'require \"/app/vendor/autoload.php\"; \$k=trim(shell_exec(\"grep ^AI_AUTH_KEY= /app/.env | cut -d= -f2-\")); echo strlen(\$k).\" kunci\\n\";'"
