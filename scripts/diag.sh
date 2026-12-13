#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
TOK=$(docker exec "$C" php artisan tinker --execute='
$u=\App\Models\User::find(1);
$t=$u->createToken("diag-hr");
echo "TOKEN=".$t->accessToken->id."|".$t->plainTextToken;
' 2>/dev/null | grep -o "TOKEN=.*" | sed 's/^TOKEN=//')
TID=$(echo "$TOK" | cut -d'|' -f1); PT=$(echo "$TOK" | cut -d'|' -f2)
echo "A_prefix=$(docker exec "$C" php artisan tinker --execute='echo "P=".config("app.api_prefix");' 2>/dev/null | grep -o 'P=.*')"
docker exec "$C" sh -c "curl -s -o /tmp/r.json -w 'B_http=%{http_code}' -X POST 'http://127.0.0.1:8000/api/v2/ranking' -H 'Authorization: Bearer $PT' -H 'Accept: application/json' -d 'class=1&type=1'"
echo
echo "C_head=$(docker exec "$C" sh -c 'head -c 220 /tmp/r.json')"
echo "D_mysterious=$(docker exec "$C" sh -c 'grep -o Mysterious /tmp/r.json | head -1')"
echo "E_hidden=$(docker exec "$C" sh -c 'grep -o "\"hidden\":true" /tmp/r.json | head -1')"
docker exec "$C" php artisan tinker --execute="\Laravel\Sanctum\PersonalAccessToken::find($TID)?->delete();" >/dev/null 2>&1
echo "DIAG_SELESAI"
