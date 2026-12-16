#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
D=/app/public/mini-game/crazyfruit
echo "== index.html =="
docker exec $C cat $D/index.html | cut -c1-260
echo "== rezo-bridge.js (cari batas) =="
docker exec $C sh -c "wc -c $D/rezo-bridge.js; grep -nE 'Too many|many requests|429|limit|max|min|throttle|setTimeout|cooldown|busy|submitFlow|betAmount|chips' $D/rezo-bridge.js | cut -c1-210 | head -50"
echo "== sync.js dialog.js =="
docker exec $C sh -c "grep -nE 'Too many|many requests|429|limit|throttle|submitFlow' $D/sync.js $D/dialog.js $D/rank.js | cut -c1-210 | head -20"
echo "== bundle js: kalimat 'Too many' =="
docker exec $C sh -c "grep -l 'Too many requests' $D/assets/*.js 2>/dev/null | head -3"
docker exec $C sh -c "for f in \$(grep -l 'Too many requests' $D/assets/*.js 2>/dev/null | head -1); do grep -o '.\{160\}Too many requests.\{160\}' \$f | head -3; done"
