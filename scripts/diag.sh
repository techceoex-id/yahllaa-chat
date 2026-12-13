#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" sh -c 'cd /app && php -l Modules/Vip/Http/Middleware/HideRankingRows.php && php -l Modules/Vip/Providers/VipServiceProvider.php'
docker exec "$C" php artisan optimize:clear >/dev/null 2>&1
docker exec "$C" php artisan octane:reload >/dev/null 2>&1
sleep 8
echo "A_size_ranking=$(docker exec "$C" sh -c 'wc -c < /app/Modules/Ranking/Services/RankingService.php')"
echo "B_rute=$(docker exec "$C" php artisan route:list --json 2>/dev/null | python3 -c "
import json,sys
print([r['method'].split('|')[0]+' '+r['uri'] for r in json.load(sys.stdin) if r['uri'].startswith('api/ranking')])")"
TOK=$(docker exec "$C" php artisan tinker --execute='$t=\App\Models\User::find(1)->createToken("diag-rk"); echo "TOKEN=".$t->accessToken->id."|".$t->plainTextToken;' 2>/dev/null | grep -o "TOKEN=.*" | sed 's/^TOKEN=//')
TID=$(echo "$TOK" | cut -d'|' -f1); PT=$(echo "$TOK" | cut -d'|' -f2)
for CL in 1 2 3; do
  CODE=$(docker exec "$C" sh -c "curl -s -o /tmp/r.json -w '%{http_code}' -X POST 'http://127.0.0.1:8000/api/ranking' -H 'Authorization: Bearer $PT' -H 'Accept: application/json' -H 'Content-Type: application/json' -d '{\"class\":$CL,\"type\":1}'")
  echo "C_class$CL http=$CODE size=$(docker exec "$C" sh -c 'wc -c < /tmp/r.json') mysterious=$(docker exec "$C" sh -c 'grep -o Mysterious /tmp/r.json | head -1') hidden=$(docker exec "$C" sh -c 'grep -o "\"hidden\":true" /tmp/r.json | head -1')"
done
docker exec "$C" php artisan tinker --execute="\Laravel\Sanctum\PersonalAccessToken::find($TID)?->delete();" >/dev/null 2>&1
echo "DIAG_SELESAI"
