#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
echo "A_route:"; docker exec "$C" php artisan route:list --path=ranking --json 2>/dev/null | python3 -c "
import json,sys
for r in json.load(sys.stdin): print('R', r['method'].split('|')[0], r['uri'])" | head -8
TOK=$(docker exec "$C" php artisan tinker --execute='$t=\App\Models\User::find(1)->createToken("diag-rk"); echo "TOKEN=".$t->accessToken->id."|".$t->plainTextToken;' 2>/dev/null | grep -o "TOKEN=.*" | sed 's/^TOKEN=//')
TID=$(echo "$TOK" | cut -d'|' -f1); PT=$(echo "$TOK" | cut -d'|' -f2)
for P in "api/v2/ranking" "api/ranking" "api/v1/ranking"; do
  CODE=$(docker exec "$C" sh -c "curl -s -o /tmp/r.json -w '%{http_code}' -X POST 'http://127.0.0.1:8000/$P' -H 'Authorization: Bearer $PT' -H 'Accept: application/json' -d 'class=1&type=1'")
  echo "B_$P http=$CODE $(docker exec "$C" sh -c 'head -c 260 /tmp/r.json')"
done
docker exec "$C" php artisan tinker --execute="\Laravel\Sanctum\PersonalAccessToken::find($TID)?->delete();" >/dev/null 2>&1
echo "DIAG_SELESAI"
