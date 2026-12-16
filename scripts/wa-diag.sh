#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
F=/app/app/Http/Controllers/MiniGameWallet2Controller.php
echo "== konstanta GREEDY =="
docker exec $C sh -c "grep -nA12 'const GREEDY' $F | cut -c1-160"
echo "== catat() menulis ke =="
docker exec $C sh -c "sed -n '116,124p' $F"
echo "== log taruhan greedy terakhir =="
docker exec $C sh -c 'ls /app/storage/logs/ | head; tail -30 /app/storage/logs/greedy*.log 2>/dev/null | cut -c1-200'
echo "== setelan greedy =="
docker exec $C php artisan tinker --execute='foreach (DB::table("mini_game_settings")->get(["slug","bet","rate","chips","staked","paid"]) as $r) echo json_encode($r)."\n";' 2>&1 | grep -v -i warning | tail -6
echo "== index.html greedy =="
docker exec $C cat /app/public/mini-game/greedy/index.html | cut -c1-300
echo "== rezo-bridge.js: bagian bet/gagal =="
docker exec $C sh -c "grep -nE 'Taruhan gagal|gagal|bet|amount|chip|limit|max' /app/public/mini-game/greedy/rezo-bridge.js | cut -c1-200 | head -40"
