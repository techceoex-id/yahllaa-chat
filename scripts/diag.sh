#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
PFX=$(docker exec "$C" php artisan tinker --execute='echo "PFX=".config("app.api_prefix");' 2>/dev/null | grep -o "PFX=.*" | sed 's/PFX=//')
echo "A_prefix=[$PFX]"
TOK=$(docker exec "$C" php artisan tinker --execute='$t=\App\Models\User::find(1)->createToken("diag-rk"); echo "TOKEN=".$t->accessToken->id."|".$t->plainTextToken;' 2>/dev/null | grep -o "TOKEN=.*" | sed 's/^TOKEN=//')
TID=$(echo "$TOK" | cut -d'|' -f1); PT=$(echo "$TOK" | cut -d'|' -f2)
for CL in 1 2 3 4 5; do
  CODE=$(docker exec "$C" sh -c "curl -s -o /tmp/r.json -w '%{http_code}' -X POST 'http://127.0.0.1:8000/$PFX/ranking' -H 'Authorization: Bearer $PT' -H 'Accept: application/json' -d 'class=$CL&type=1'")
  echo "B_class$CL http=$CODE $(docker exec "$C" sh -c 'head -c 200 /tmp/r.json')"
done
docker exec "$C" sh -c "curl -s -o /tmp/r.json -X POST 'http://127.0.0.1:8000/$PFX/ranking' -H 'Authorization: Bearer $PT' -H 'Accept: application/json' -d 'class=1&type=1'"
echo "C_mysterious=$(docker exec "$C" sh -c 'grep -o "Mysterious" /tmp/r.json | head -1')"
echo "D_hidden=$(docker exec "$C" sh -c 'grep -o "\"hidden\":true" /tmp/r.json | head -1')"
echo "E_ukuran=$(docker exec "$C" sh -c 'wc -c < /tmp/r.json')"
docker exec "$C" php artisan tinker --execute="\Laravel\Sanctum\PersonalAccessToken::find($TID)?->delete();" >/dev/null 2>&1
echo "DIAG_SELESAI"
