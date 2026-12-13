#!/usr/bin/env bash
set -u
echo "=== isi public unduh ==="
docker exec appgo-appgo-app-1 sh -c 'ls -l /app/public/unduh 2>&1 | head -12'
echo "=== mount public ==="
docker inspect appgo-appgo-app-1 --format '{{range .Mounts}}{{.Source}} -> {{.Destination}}{{"\n"}}{{end}}' | grep -i public
echo "=== uji http ==="
for u in /unduh/ai-avatar.png /unduh/logo.png /unduh/version.json; do echo -n "$u "; curl -s -o /dev/null -w "%{http_code}\n" -m 10 "https://api.yahllaachat.my.id$u"; done
echo "=== versi ==="
curl -s -m 10 https://api.yahllaachat.my.id/unduh/version.json
echo
echo "DIAG_SELESAI"
