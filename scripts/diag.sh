#!/usr/bin/env bash
set -u
echo "--- nginx ai ---"
grep -rn "ai.yahllaachat" /etc/nginx/ /etc/nginx/conf.d/ 2>/dev/null | head -8 | cut -c1-180
echo "--- cari index ai ---"
find / -maxdepth 5 -path /proc -prune -o -type d -name "*ai*" -print 2>/dev/null | grep -v -E "node_modules|/usr/|/sys/|python|/lib" | head -10
echo "--- logo ---"
ls -l /var/www/*/public/unduh/logo.png /var/www/*/unduh/logo.png 2>/dev/null | cut -c1-160
echo "--- docker ---"
docker ps --format '{{.Names}} {{.Image}}' | head -10
echo "DIAG_SELESAI"
