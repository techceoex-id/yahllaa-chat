#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
T=$(docker exec $C php artisan tinker --execute='$u=App\Models\User::query()->find(56); echo $u->createToken("diag")->plainTextToken;' 2>/dev/null | tail -1)
echo "== mentah v1/search?keywords=100001 =="
curl -s -m 20 -w "\nHTTP:%{http_code}\n" -H "Authorization: Bearer $T" -H "Accept: application/json" "https://api.yahllaachat.my.id/api/v1/search?keywords=100001" | cut -c1-900
