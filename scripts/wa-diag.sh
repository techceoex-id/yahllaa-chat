#!/usr/bin/env bash
set -u
IMG=mysql:8.0
VOL=/var/lib/docker/volumes/appgo_mysql-data/_data
DB=$(docker exec appgo-mysql-1 sh -lc 'printenv MYSQL_DATABASE')
echo "db=$DB"
docker run --rm -v "$VOL":/var/lib/mysql:ro --entrypoint sh $IMG -c 'ls -la /usr/bin/mysqlbinlog; /usr/bin/mysqlbinlog --version' 2>&1 | head -3
echo "== ekstrak ke berkas =="
mkdir -p /tmp/bl
for f in 000003 000007; do
  docker run --rm -v "$VOL":/var/lib/mysql:ro --entrypoint sh $IMG -c "/usr/bin/mysqlbinlog -vv --base64-output=DECODE-ROWS --database=$DB /var/lib/mysql/binlog.$f 2>/dev/null | grep -E -A40 '^### (INSERT INTO|UPDATE|DELETE FROM) .$DB.\.(vip_wares|vip_levels)\b' " > /tmp/bl/vip_$f.txt 2>/dev/null
  echo "binlog.$f -> $(wc -l < /tmp/bl/vip_$f.txt) baris"
done
echo "== ringkas aksi =="
cat /tmp/bl/vip_*.txt | grep -E '^### (INSERT INTO|UPDATE|DELETE FROM)' | sort | uniq -c
