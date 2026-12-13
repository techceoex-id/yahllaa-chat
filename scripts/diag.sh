#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
TOK=$(docker exec "$C" php artisan tinker --execute='$t=\App\Models\User::find(1)->createToken("diag-rk"); echo "TOKEN=".$t->accessToken->id."|".$t->plainTextToken;' 2>/dev/null | grep -o "TOKEN=.*" | sed 's/^TOKEN=//')
TID=$(echo "$TOK" | cut -d'|' -f1); PT=$(echo "$TOK" | cut -d'|' -f2)
docker exec "$C" sh -c ': > /tmp/marker; date +%s > /tmp/marker'
CODE=$(docker exec "$C" sh -c "curl -s -o /tmp/r.json -w '%{http_code}' -X POST 'http://127.0.0.1:8000/api/ranking' -H 'Authorization: Bearer $PT' -H 'Accept: application/json' -H 'Content-Type: application/json' -d '{\"class\":1,\"type\":1}'")
echo "B_http=$CODE"
echo "C_body=$(docker exec "$C" sh -c 'head -c 400 /tmp/r.json')"
CODE2=$(docker exec "$C" sh -c "curl -s -o /tmp/r2.json -w '%{http_code}' -X POST 'http://127.0.0.1:8000/api/ranking' -H 'Authorization: Bearer $PT' -H 'Accept: application/json' -H 'Content-Type: application/json' -d '{\"class\":1,\"type\":1,\"is_home\":false}'")
echo "D_http2=$CODE2 size=$(docker exec "$C" sh -c 'wc -c < /tmp/r2.json')"
echo "E_mysterious=$(docker exec "$C" sh -c 'grep -o Mysterious /tmp/r2.json | head -1')"
echo "F_log:"; docker exec "$C" sh -c 'tail -n 80 /app/storage/logs/laravel-*.log 2>/dev/null | grep -iE "ranking|ERROR" | grep -v "appgo.sync" | tail -4 | cut -c1-360'
docker exec "$C" php artisan tinker --execute="\Laravel\Sanctum\PersonalAccessToken::find($TID)?->delete();" >/dev/null 2>&1
echo "DIAG_SELESAI"
