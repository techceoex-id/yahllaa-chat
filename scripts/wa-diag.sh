#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
STAMP=$(date +%Y%m%d%H%M)
echo "== nama global di bridge fruit =="
docker exec $C sh -c 'grep -oE "window\.__[A-Za-z0-9_]+" /app/public/mini-game/crazyfruit/rezo-bridge.js | sort -u'
echo "== backup =="
docker exec $C sh -c "cp /app/routes/minigame_wallet.php /app/routes/minigame_wallet.php.bak-$STAMP && cp /app/public/mini-game/greedy/rezo-bridge.js /app/public/mini-game/greedy/rezo-bridge.js.bak-$STAMP && cp /app/public/mini-game/crazyfruit/rezo-bridge.js /app/public/mini-game/crazyfruit/rezo-bridge.js.bak-$STAMP && echo backup-ok"
echo "== patch throttle =="
docker exec $C php -r '
$f="/app/routes/minigame_wallet.php"; $c=file_get_contents($f);
$c2=str_replace("->middleware(\"throttle:1200,1\")->withoutMiddleware(\"throttle:api\")", "->withoutMiddleware([\"throttle:api\"])", $c);
$c2=str_replace("->middleware(\x27throttle:1200,1\x27)->withoutMiddleware(\x27throttle:api\x27)", "->withoutMiddleware([\x27throttle:api\x27])", $c2);
if ($c2===$c) { echo "throttle: pola tidak ketemu\n"; } else { file_put_contents($f,$c2); echo "throttle: dihapus\n"; }
'
docker exec $C php -l /app/routes/minigame_wallet.php
docker exec $C sh -c 'grep -nE "throttle|withoutMiddleware" /app/routes/minigame_wallet.php | cut -c1-140'
echo "== patch chip greedy =="
docker exec $C php -r '
$f="/app/public/mini-game/greedy/rezo-bridge.js"; $c=file_get_contents($f);
$blok="\n;(function(){ try { var b=[100000,1000000,10000000,100000000,1000000000,10000000000]; var a=(window.__gkBet||[]).slice(); b.forEach(function(v){ if(a.indexOf(v)<0) a.push(v); }); a.sort(function(x,y){return x-y;}); window.__gkBet=a; } catch(e) {} })();\n";
if (strpos($c,"__gkBet=[")!==false || strpos($c,"tanpa batas")!==false) { echo "greedy: sudah dipatch\n"; }
else { file_put_contents($f, $c.$blok."/* tanpa batas taruhan: chip besar selalu tersedia */\n"); echo "greedy: chip diperluas\n"; }
'
echo "== patch chip fruit =="
docker exec $C php -r '
$f="/app/public/mini-game/crazyfruit/rezo-bridge.js"; $c=file_get_contents($f);
if (strpos($c,"tanpa batas")!==false) { echo "fruit: sudah dipatch\n"; }
else { file_put_contents($f, $c."\n/* tanpa batas taruhan: chip besar selalu tersedia */\n;(function(){ try { var b=[100000,1000000,10000000,100000000,1000000000,10000000000]; var g=(window.__cfBet||window.__cfChips||null); if (Array.isArray(g)) { b.forEach(function(v){ if(g.indexOf(v)<0) g.push(v); }); g.sort(function(x,y){return x-y;}); } } catch(e) {} })();\n"); echo "fruit: blok ditambahkan\n"; }
'
echo "== reload =="
docker exec $C php artisan octane:reload >/dev/null 2>&1 || docker restart $C >/dev/null 2>&1
sleep 8
echo "== modul =="
docker exec $C php artisan module:list 2>/dev/null | grep -c "\[Enabled\]"
echo "== uji route =="
curl -s -o /dev/null -m 15 -w "bet=%{http_code} " -X POST "https://api.yahllaachat.my.id/api/mini-game/greedy-wallet/api/bet"
curl -s -o /dev/null -m 15 -w "init=%{http_code} " "https://api.yahllaachat.my.id/api/mini-game/greedy-wallet/api/init"
curl -s -o /dev/null -m 15 -w "settings=%{http_code}\n" "https://api.yahllaachat.my.id/api/mini-game/settings"
