#!/usr/bin/env bash
set -u
IMG=mysql:8.0-debian
VOL=/var/lib/docker/volumes/appgo_mysql-data/_data
DB=app_go
mkdir -p /tmp/bl
for f in 000003 000004 000005 000006 000007; do
  docker run --rm -v "$VOL":/var/lib/mysql:ro $IMG sh -c "mysqlbinlog -vv --base64-output=DECODE-ROWS --database=$DB /var/lib/mysql/binlog.$f 2>/dev/null | grep -E -A30 '^### (INSERT INTO|UPDATE|DELETE FROM) .$DB.\.(vip_wares|vip_levels)' " > /tmp/bl/v_$f.txt 2>/dev/null
  echo "binlog.$f: $(wc -l < /tmp/bl/v_$f.txt) baris"
done
echo "== ringkas aksi per tabel =="
cat /tmp/bl/v_*.txt | grep -E '^### (INSERT INTO|UPDATE|DELETE FROM)' | sort | uniq -c
echo "== DELETE vip_wares / vip_levels (siapa yang hapus) =="
grep -h -B1 -A14 "DELETE FROM .app_go.\.vip_wares" /tmp/bl/v_*.txt | head -40
echo "== INSERT vip_wares terakhir =="
grep -h -A14 "INSERT INTO .app_go.\.vip_wares" /tmp/bl/v_*.txt | head -60
