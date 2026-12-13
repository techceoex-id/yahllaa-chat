#!/usr/bin/env bash
set -u
echo "=== cari logo.png ==="
find / -xdev -name "logo.png" -not -path "/proc/*" -not -path "/sys/*" 2>/dev/null | head -10
echo "=== caddy ==="
docker inspect appgo-caddy-1 --format '{{range .Mounts}}{{.Source}} -> {{.Destination}}{{"\n"}}{{end}}' | head -8
docker exec appgo-caddy-1 sh -c 'cat /etc/caddy/Caddyfile 2>/dev/null | head -40' 2>&1 | cut -c1-160
echo "DIAG_SELESAI"
