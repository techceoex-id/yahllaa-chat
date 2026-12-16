#!/usr/bin/env bash
set -u
R=appgo-redis-1
echo "== disk host =="
df -h / /var/lib/docker 2>&1 | head -4
echo "== redis log =="
docker logs --tail 14 $R 2>&1 | cut -c1-200
echo "== redis persist =="
docker exec $R redis-cli info persistence 2>&1 | grep -E "rdb_last_bgsave_status|rdb_last_save_time|rdb_changes" 
docker exec $R redis-cli config get dir 2>&1
docker exec $R sh -c 'ls -la /data 2>&1 | head; df -h /data 2>&1 | tail -1'
echo "== docker disk =="
docker system df 2>&1 | head -6
