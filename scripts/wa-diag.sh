#!/usr/bin/env bash
set -u
echo "== isi cadangan sql: ada tabel vip? =="
for f in $(find / -xdev -maxdepth 5 \( -name "db-backup-2026-12-02-2006.sql" -o -name "backup-games-2026-12-04-2019.sql" \) 2>/dev/null); do
  echo "$f $(du -h $f | cut -f1)"; grep -c -E "vip_wares|vip_levels" "$f"
done
echo "== mysqlbinlog via image mysql =="
IMG=$(docker inspect appgo-mysql-1 --format '{{.Config.Image}}')
echo "image=$IMG"
VOL=$(docker inspect appgo-mysql-1 --format '{{range .Mounts}}{{if eq .Destination "/var/lib/mysql"}}{{.Source}}{{end}}{{end}}')
echo "vol=$VOL"
docker run --rm -v "$VOL":/var/lib/mysql:ro --entrypoint sh "$IMG" -c 'which mysqlbinlog || ls /usr/bin | grep -i binlog || echo "image tanpa mysqlbinlog"'
