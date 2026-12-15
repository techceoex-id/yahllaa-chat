#!/usr/bin/env bash
set -u
IMG=mysql:8.0
VOL=/var/lib/docker/volumes/appgo_mysql-data/_data
echo "== image ada mysqlbinlog? =="
docker run --rm --entrypoint sh $IMG -c 'ls /usr/bin | grep -iE "^mysql" | tr "\n" " "'
echo
echo "== baca binlog.000007 awal =="
docker run --rm -v "$VOL":/var/lib/mysql:ro --entrypoint sh $IMG -c '[ -x /usr/bin/mysqlbinlog ] && /usr/bin/mysqlbinlog --base64-output=DECODE-ROWS /var/lib/mysql/binlog.000007 2>&1 | head -5 || echo "TIDAK ADA mysqlbinlog di image"'
echo "== cari alternatif: python mysql-replication =="
python3 -c "import pymysqlreplication" 2>&1 | head -1
pip download mysql-replication==1.0.9 -d /tmp/pp -q 2>&1 | tail -1
