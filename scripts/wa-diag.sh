#!/usr/bin/env bash
set -u
echo "== sebelum =="; df -h / | tail -1
echo "== hapus build cache docker =="
docker builder prune -af 2>&1 | tail -2
echo "== hapus image yang tidak dipakai (volume & container aktif aman) =="
docker image prune -af 2>&1 | tail -2
echo "== log sistem lama =="
journalctl --vacuum-size=100M 2>&1 | tail -1
find /var/log -type f -name "*.gz" -delete 2>/dev/null
find /var/log -type f -name "*.[0-9]" -delete 2>/dev/null
echo "== sesudah =="; df -h / | tail -1
echo "== pulihkan redis dan app =="
docker exec appgo-redis-1 redis-cli config set stop-writes-on-bgsave-error yes >/dev/null 2>&1
docker exec appgo-redis-1 redis-cli bgsave 2>&1
sleep 8
docker exec appgo-redis-1 redis-cli info persistence 2>&1 | grep rdb_last_bgsave_status
docker exec appgo-appgo-app-1 supervisorctl restart octane 2>&1 | tail -2
sleep 12
echo "== uji =="
curl -s -o /dev/null -m 15 -w "api up: %{http_code}\n" "https://api.yahllaachat.my.id/up"
