#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== MiniGameInject =="
docker exec $C sh -c 'grep -nE "429|throttle|Too many|limit|max|bet|amount" /app/app/Http/Middleware/MiniGameInject.php | cut -c1-200 | head -30; wc -l /app/app/Http/Middleware/MiniGameInject.php'
echo "== uji rate (user 56): 40 panggilan userInfo =="
T=$(docker exec $C php artisan tinker --execute='$u=App\Models\User::query()->find(56); echo $u->createToken("diag")->plainTextToken;' 2>/dev/null | tail -1)
for i in $(seq 1 40); do curl -s -o /dev/null -m 10 -w "%{http_code} " -H "Authorization: Bearer $T" "https://api.yahllaachat.my.id/api/mini-game/crazyfruit/wave/game/userInfo"; done; echo
echo "== header rate limit =="
curl -s -D - -o /dev/null -m 10 -H "Authorization: Bearer $T" "https://api.yahllaachat.my.id/api/mini-game/crazyfruit/wave/game/userInfo" | grep -iE "ratelimit|retry|HTTP/"
echo "== saldo user 56 sebelum/sesudah submitFlow kecil =="
docker exec $C php artisan tinker --execute='
$col=null; foreach (["coin_balance","coin","coins","balance","money"] as $c) { if (Schema::hasColumn("users",$c)) { $col=$c; break; } }
echo "kolom=$col saldo=".DB::table("users")->where("id",56)->value($col)."\n";' 2>&1 | grep -v -i warning | tail -2
