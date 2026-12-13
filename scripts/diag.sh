#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
echo "A_status:"; docker exec "$C" sh -c 'grep -io "\"Ranking\"[^,}]*" /app/storage/app/modules_statuses.json; ls -la /app/storage/app/modules_statuses.json'
echo "B_provider:"; docker exec "$C" sh -c 'ls -la /app/Modules/Ranking/Routes/ /app/Modules/Ranking/Providers/ 2>&1 | head -12'
echo "C_routes_ranking:"; docker exec "$C" php artisan route:list --json 2>/dev/null | python3 -c "
import json,sys
for r in json.load(sys.stdin):
    if r['uri'].startswith('api/ranking') or 'RankingController' in str(r.get('action','')): print('R', r['method'].split('|')[0], r['uri'], '->', str(r.get('action',''))[-60:])" | head -10
echo "D_route_cache:"; docker exec "$C" sh -c 'ls -la /app/bootstrap/cache/ | grep -i route'
echo "DIAG_SELESAI"
