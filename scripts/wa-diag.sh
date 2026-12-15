#!/usr/bin/env bash
set -u
DBC=appgo-mysql-1
echo "== alat =="
docker exec $DBC sh -lc 'command -v mysqlbinlog mariadb-binlog || echo "tidak ada mysqlbinlog"'
echo "== versi =="
docker exec $DBC sh -lc 'mysqld --version 2>&1 | head -1'
echo "== cari tabel vip di binlog 7 (ringkas) =="
docker exec $DBC sh -lc 'mysqlbinlog -vv --base64-output=DECODE-ROWS --database=$(printenv MYSQL_DATABASE) /var/lib/mysql/binlog.000007 2>/dev/null | grep -nE "^### (INSERT INTO|UPDATE|DELETE FROM) .vip_(wares|levels)." | awk -F: "{print \$2}" | sort | uniq -c | head' 2>&1 | head -12
