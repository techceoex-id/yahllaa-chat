#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
DBC=$(docker ps --format '{{.Names}}' | grep -iE "mysql|mariadb|db" | head -1)
echo "== wadah db: $DBC =="
echo "== mysqlbinlog =="
docker exec $DBC sh -lc 'which mysqlbinlog mariadb-binlog 2>/dev/null; ls /var/lib/mysql/binlog.* 2>/dev/null | head; ls -la /var/lib/mysql/binlog.* 2>/dev/null | head -9'
echo "== rentang waktu binlog =="
for f in 000001 000002 000003 000004 000005 000006 000007; do
  docker exec $DBC sh -lc "mysqlbinlog --base64-output=DECODE-ROWS /var/lib/mysql/binlog.$f 2>/dev/null | grep -m1 -E '^#[0-9]{6}' | head -1; mysqlbinlog /var/lib/mysql/binlog.$f 2>/dev/null | grep -E '^#[0-9]{6} ' | tail -1" 2>&1 | sed "s/^/$f: /"
done
