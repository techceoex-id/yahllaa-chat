#!/usr/bin/env bash
set -u
IMG=mysql:8.0-debian
VOL=/var/lib/docker/volumes/appgo_mysql-data/_data
docker run --rm -v "$VOL":/var/lib/mysql:ro $IMG sh -c 'mysqlbinlog -vv --base64-output=DECODE-ROWS /var/lib/mysql/binlog.000007 2>/dev/null | grep -n -E "vip_wares|vip_levels" -A25 | head -400'
