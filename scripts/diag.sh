#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
echo "C_container: $C"
TOK=$(docker exec "$C" php artisan tinker --execute='
$row = \DB::table("f_vip__bag_items")->where("is_worn",1)->where("expires_at",">",now())->orderByDesc("id")->first();
$uid = $row ? (int)$row->user_id : 1;
$u = \App\Models\User::find($uid);
echo "UID=".$uid." TOKEN=".$u->createToken("diag")->plainTextToken."\n";
' 2>&1 | grep -o "UID=[0-9]* TOKEN=.*" | tail -1)
UID_=$(echo "$TOK" | sed -E 's/UID=([0-9]+).*/\1/')
T=$(echo "$TOK" | sed -E 's/.*TOKEN=//')
echo "C_uid: $UID_"
for u in "api/v2/profile/get/$UID_" "api/v2/moments/feed" "api/v2/moment/moments/feed"; do
  body=$(docker exec "$C" curl -s -H "Authorization: Bearer $T" -H "Accept: application/json" "http://127.0.0.1/$u" 2>/dev/null)
  code=$(printf '%s' "$body" | head -c 1)
  has_c=$(printf '%s' "$body" | grep -o '"colored_name"' | head -1)
  has_c2=$(printf '%s' "$body" | grep -o '"color_name"' | head -1)
  len=$(printf '%s' "$body" | wc -c)
  echo "C_url: $u len=$len colored_name=${has_c:-tidak} color_name=${has_c2:-tidak}"
done
echo "DIAG_SELESAI"
