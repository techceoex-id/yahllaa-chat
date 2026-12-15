#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== alat binlog di host =="
command -v mysqlbinlog mysqldump 2>/dev/null || echo "host: tidak ada"
echo "== alat binlog di container db =="
docker exec appgo-mysql-1 sh -lc 'ls /usr/bin | grep -i -E "binlog|mysqldump" || echo "container: tidak ada"'
echo "== cadangan .sql di host =="
find / -xdev -maxdepth 5 \( -name "*.sql" -o -name "*.sql.gz" -o -name "*.sql.zst" \) -newermt "-20 days" -size +100k 2>/dev/null | head -10
echo "== cron backup =="
crontab -l 2>/dev/null | head -10
ls -laht /root 2>/dev/null | head -8
