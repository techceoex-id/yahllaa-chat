#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== log app 30 baris =="
docker logs --tail 30 $C 2>&1 | cut -c1-200
echo "== caddy log =="
docker logs --tail 8 appgo-caddy-1 2>&1 | cut -c1-200
echo "== proses di app =="
docker exec $C sh -c 'ps aux 2>/dev/null | head -8' 2>&1 | cut -c1-160
echo "== curl internal =="
docker exec $C sh -c 'curl -s -o /dev/null -m 8 -w "%{http_code}\n" http://127.0.0.1:8000/up' 2>&1
echo "== restart worker octane =="
timeout 90 docker exec $C php artisan octane:reload 2>&1 | tail -3
sleep 6
echo "== sesudah reload =="
curl -s -o /dev/null -m 15 -w "%{http_code}\n" "https://api.yahllaachat.my.id/up"
