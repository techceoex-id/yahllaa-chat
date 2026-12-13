#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
echo "A_perintah=$(docker exec "$C" php artisan list --raw 2>/dev/null | grep -E "^feature" | tr "\n" "|" | cut -c1-300)"
echo "B_folder=$(docker exec "$C" sh -c 'ls /app/Features 2>/dev/null | tr "\n" " " ; echo; find /app -maxdepth 3 -name "signing-local.pub" 2>/dev/null | tr "\n" " "')"
echo "DIAG_SELESAI"
