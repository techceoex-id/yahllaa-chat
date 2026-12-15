#!/usr/bin/env bash
set -u
IMG=mysql:8.0-debian
VOL=/var/lib/docker/volumes/appgo_mysql-data/_data
echo "== uji baca binlog.000007 =="
docker run --rm -v "$VOL":/var/lib/mysql:ro $IMG sh -c 'mysqlbinlog -vv --base64-output=DECODE-ROWS /var/lib/mysql/binlog.000007 2>&1 | head -4'
echo "== tabel yang disentuh (semua binlog, 50 teratas) =="
for f in 000003 000007; do
  docker run --rm -v "$VOL":/var/lib/mysql:ro $IMG sh -c "mysqlbinlog -vv --base64-output=DECODE-ROWS /var/lib/mysql/binlog.$f 2>/dev/null | grep -oE '^### (INSERT INTO|UPDATE|DELETE FROM) [^ ]+' | sort | uniq -c | sort -rn | head -40" | sed "s/^/$f /"
done
echo "== sebut vip? =="
docker run --rm -v "$VOL":/var/lib/mysql:ro $IMG sh -c 'mysqlbinlog -vv --base64-output=DECODE-ROWS /var/lib/mysql/binlog.000007 2>/dev/null | grep -ciE "vip_wares|vip_levels"'
