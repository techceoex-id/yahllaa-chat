#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
echo "A_kunci=$(docker exec "$C" sh -c 'ls -la /var/local/keys/ 2>/dev/null | tail -3 | tr "\n" "|"')"
echo "B_pub=$(docker exec "$C" sh -c 'ls -la /app/Features/ 2>/dev/null | tr "\n" "|"')"
echo "C_status=$(docker exec "$C" php artisan feature:status 2>&1 | grep -iE "voice|mall|disabled|enabled" | head -8 | tr "\n" "|" | cut -c1-300)"
echo "DIAG_SELESAI"
