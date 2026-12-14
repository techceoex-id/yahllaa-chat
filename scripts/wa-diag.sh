#!/usr/bin/env bash
set -u
echo "== containers =="; docker ps --format '{{.Names}} | {{.Image}} | {{.Ports}}' | head -12
echo "== cari node =="
for n in $(docker ps --format '{{.Names}}'); do
  if docker exec "$n" sh -lc 'command -v node >/dev/null 2>&1' 2>/dev/null; then
    echo "node_container=$n"
    docker exec "$n" sh -lc 'ls -la /app/.authkey /app/authkey 2>/dev/null | head -3; ls /app | head -8'
    break
  fi
done
PHP=$(for x in $(docker ps --format '{{.Names}}'); do docker exec "$x" sh -lc 'command -v php >/dev/null 2>&1' 2>/dev/null && echo "$x" && break; done)
echo "php_container=$PHP"
echo "== uji jangkauan dari php =="
for host in web-ai webai appgo-web-ai 127.0.0.1 host.docker.internal; do
  code=$(docker exec "$PHP" sh -lc "curl -s -o /dev/null -w '%{http_code}' -m 6 http://$host:8080/auth/config" 2>/dev/null)
  echo "$host:8080 -> ${code:-gagal}"
done
