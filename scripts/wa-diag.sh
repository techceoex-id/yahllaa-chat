#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== folder mini-game =="
docker exec $C sh -lc 'ls -la /app/public/mini-game 2>/dev/null | head -20'
echo "== file bikini =="
docker exec $C sh -lc 'ls -la /app/public/mini-game/bikini 2>/dev/null | head -20'
echo "== bet di js bikini =="
docker exec $C sh -lc 'grep -rohiE "(bet[A-Za-z]*\s*[:=]\s*[^,;]{0,60}|[0-9]{3,7}\s*(coins|koin))" /app/public/mini-game/bikini/*.js /app/public/mini-game/bikini/*.html 2>/dev/null | sort -u | head -30'
echo "== controller bet =="
docker exec $C sh -lc 'grep -niE "bet|amount|price|stake|panel|setting" /app/app/Http/Controllers/MiniGameWalletController.php | head -25'
echo "== tabel setelan game =="
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
foreach (DB::select("show tables") as $t) { $n=array_values((array)$t)[0];
  if (preg_match("/game/i",$n)) { $c=DB::getSchemaBuilder()->getColumnListing($n); echo $n." rows=".DB::table($n)->count()." [".implode(",",array_slice($c,0,10))."]\n"; } }
' 2>&1 | tail -14
