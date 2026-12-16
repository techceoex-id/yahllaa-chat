#!/usr/bin/env bash
set -u
echo "== containers =="
docker ps -a --format '{{.Names}} | {{.Status}}' 2>&1 | head -12
echo "== mysql log (ekor) =="
M=$(docker ps -a --format '{{.Names}}' | grep -i mysql | head -1)
echo "mysql container: $M"
docker logs --tail 25 "$M" 2>&1 | cut -c1-220
echo "== disk & memori =="
df -h / 2>&1 | tail -2
free -m 2>&1 | head -2
echo "== log app (ekor) =="
docker logs --tail 12 appgo-appgo-app-1 2>&1 | cut -c1-220
