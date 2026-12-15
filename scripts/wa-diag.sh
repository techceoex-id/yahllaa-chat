#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== mini_game_settings =="
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
foreach (DB::table("mini_game_settings")->get() as $r) echo json_encode($r, JSON_UNESCAPED_SLASHES)."\n";
' 2>&1 | tail -6
echo "== BETS di engine =="
docker exec $C sh -lc 'grep -rn "BETS" /app/app/Services/*Bikini* /app/app/Support/*Bikini* 2>/dev/null | head -5; find /app/app -iname "*Bikini*" | head'
echo "== daftar bet di game.js =="
docker exec $C sh -lc 'grep -oE "\[(100|200|500)[^]]{0,120}\]" /app/public/mini-game/bikini/game.js | head -8'
echo "== cara game.js ambil/mengirim bet =="
docker exec $C sh -lc 'grep -oE ".{80}bet.{80}" /app/public/mini-game/bikini/game.js | grep -iE "spin|balance|api|token" | head -8'
echo "== rute admin mini game =="
docker exec $C php artisan route:list 2>&1 | grep -iE "mini-game|minigame" | head -10
