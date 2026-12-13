#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan tinker --execute='echo "A_prefix=[".config("app.api_prefix")."]\n";' 2>&1 | grep -E "^A_" | cut -c1-120
docker exec "$C" php artisan route:list --json 2>/dev/null | python3 -c "
import json,sys
try:
    rs=json.load(sys.stdin)
except Exception as e:
    print('B_gagal', e); raise SystemExit
hits=[r for r in rs if 'profile/get' in r.get('uri','') or r.get('uri','') in ('rooms','rooms/')]
for r in hits[:6]:
    print('B_route:', r['method'], r['uri'])
print('B_total:', len(rs))
" 2>&1 | grep -E "^B_"
echo "DIAG_SELESAI"
