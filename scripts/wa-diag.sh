#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== supervisor =="
docker exec $C sh -c 'ls /var/run/supervisor* /run/supervisor* /tmp/supervisor* 2>/dev/null; grep -E "unix_http_server|file=|serverurl" /etc/supervisor/conf.d/supervisord.conf | head -5' 2>&1
echo "== start ulang octane =="
docker exec $C supervisorctl -c /etc/supervisor/conf.d/supervisord.conf restart octane 2>&1 | tail -3
sleep 3
docker exec $C supervisorctl -c /etc/supervisor/conf.d/supervisord.conf status 2>&1 | head -8
sleep 15
echo "== uji =="
curl -s -o /dev/null -m 15 -w "api up: %{http_code}\n" "https://api.yahllaachat.my.id/up"
docker exec $C php artisan module:list 2>/dev/null | grep -c "\[Enabled\]"
docker exec $C php artisan module:list 2>/dev/null | grep "\[Disabled\]" | head -4
