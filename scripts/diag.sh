#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
echo "A_routes_cached=$(docker exec "$C" php artisan tinker --execute='echo json_encode(app()->routesAreCached());' 2>/dev/null | tail -1)"
echo "B_provider_terdaftar=$(docker exec "$C" php artisan tinker --execute='echo json_encode(array_key_exists("Modules\\Ranking\\Providers\\RankingServiceProvider", app()->getLoadedProviders()));' 2>/dev/null | tail -1)"
echo "C_file_routes:"; docker exec "$C" sh -c 'cat /app/Modules/Ranking/Routes/api.php'
echo "D_config_prefix=[$(docker exec "$C" php artisan tinker --execute='echo var_export(config("app.api_prefix"), true);' 2>/dev/null | tail -1)]"
echo "E_env_prefix=[$(docker exec "$C" sh -c 'grep -E "^API_PREFIX" /app/.env 2>/dev/null')]"
echo "F_route_ranking_all:"; docker exec "$C" php artisan route:list --json 2>/dev/null | python3 -c "
import json,sys
for r in json.load(sys.stdin):
    if 'ranking' in r['uri'].lower(): print('R', r['method'].split('|')[0], r['uri'], str(r.get('action',''))[-55:])" | head -12
echo "DIAG_SELESAI"
