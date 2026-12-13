#!/bin/sh
echo "CACHE=$(grep -E '^CACHE_STORE|^CACHE_DRIVER' /app/.env | tr '\n' ' ')"
echo "WORKERS=$(ps aux | grep -c '[o]ctane')"
echo "--- nginx ai ---"
grep -rn "ai.yahllaachat" /etc/nginx 2>/dev/null | head -5 | cut -c1-160
echo "--- kandidat folder ai ---"
ls -d /var/www/*ai* /app/public/ai /opt/*ai* 2>/dev/null
echo "--- logo ---"
for f in /app/public/unduh/logo.png /var/www/*/public/unduh/logo.png; do [ -f "$f" ] && echo "LOGO $f $(md5sum "$f" | cut -d' ' -f1) $(stat -c%s "$f")"; done
