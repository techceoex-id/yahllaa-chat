#!/usr/bin/env bash
set -u
echo "A_ukuran=$(docker exec web-ai sh -c 'wc -l /app/server.js 2>/dev/null || wc -l /opt/web-ai/server.js 2>/dev/null')"
echo "B_env=$(docker exec web-ai sh -c 'sed -E "s/=.*/=<isi>/" /app/.env 2>/dev/null | tr "\n" " " | cut -c1-300')"
echo "--- server.js"
docker exec web-ai sh -c 'cat /app/server.js 2>/dev/null || cat /opt/web-ai/server.js 2>/dev/null' | head -80 | sed 's/^/C: /'
echo "DIAG_SELESAI"
