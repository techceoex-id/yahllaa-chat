#!/usr/bin/env bash
set -u
VOL=/var/lib/docker/volumes/appgo_mysql-data/_data
DB=app_go
echo "== coba image yang membawa mysqlbinlog =="
for IMG in mysql:8.0-debian mysql/mysql-server:8.0 mariadb:11; do
  echo "-- $IMG"
  timeout 100 docker pull -q $IMG >/dev/null 2>&1 && docker run --rm --entrypoint sh $IMG -c 'ls /usr/bin | grep -iE "binlog" | tr "\n" " "' 2>&1 | head -2
done
