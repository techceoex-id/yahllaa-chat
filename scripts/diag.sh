#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan route:list --json 2>/dev/null | python3 -c "
import json,sys
rows=json.load(sys.stdin)
for r in rows:
    if 'ranking' in r['uri'].lower() and ('POST' in r['method'] or 'GET' in r['method']):
        print('R', r['method'].split('|')[0], r['uri'])
" | head -12
echo "DIAG_SELESAI"
