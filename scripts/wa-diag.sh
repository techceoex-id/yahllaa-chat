#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== greedy: perluas daftar chip di sumber =="
docker exec $C php -r '
$f="/app/public/mini-game/greedy/rezo-bridge.js"; $c=file_get_contents($f);
$lama="chips = JSON.stringify(pakai.length ? pakai : [semua[0]]);";
$baru="pakai = pakai.length ? pakai : [semua[0]]; [100000,1000000,10000000,100000000,1000000000,10000000000].forEach(function(v){ if(pakai.indexOf(v)<0) pakai.push(v); }); pakai.sort(function(x,y){return x-y;}); chips = JSON.stringify(pakai);";
if (strpos($c,$baru)!==false) { echo "greedy: sudah\n"; } elseif (strpos($c,$lama)!==false) { file_put_contents($f, str_replace($lama,$baru,$c)); echo "greedy: chip dibuka\n"; } else { echo "greedy: pola tak ketemu\n"; }
'
echo "== fruit: perluas daftar chip di sumber =="
docker exec $C php -r '
$f="/app/public/mini-game/crazyfruit/rezo-bridge.js"; $c=file_get_contents($f);
$lama="chips = JSON.stringify(pakai);";
$baru="[100000,1000000,10000000,100000000,1000000000,10000000000].forEach(function(v){ if(pakai.indexOf(v)<0) pakai.push(v); }); pakai.sort(function(x,y){return x-y;}); chips = JSON.stringify(pakai);";
if (strpos($c,$baru)!==false) { echo "fruit: sudah\n"; } elseif (strpos($c,$lama)!==false) { file_put_contents($f, str_replace($lama,$baru,$c)); echo "fruit: chip dibuka\n"; } else { echo "fruit: pola tak ketemu\n"; }
'
echo "== cek hasil di berkas =="
docker exec $C sh -c 'grep -c "10000000000" /app/public/mini-game/greedy/rezo-bridge.js /app/public/mini-game/crazyfruit/rezo-bridge.js'
echo "== reload + uji =="
docker exec $C php artisan octane:reload >/dev/null 2>&1 || docker restart $C >/dev/null 2>&1
sleep 6
docker exec $C php artisan module:list 2>/dev/null | grep -c "\[Enabled\]"
curl -s -m 15 "https://api.yahllaaachat.my.id/api/mini-game/settings" -o /tmp/s.json -w "settings=%{http_code}\n"
docker exec $C sh -c 'curl -s -o /dev/null -w "js-greedy=%{http_code} " http://127.0.0.1:8000/mini-game/greedy/rezo-bridge.js; curl -s -o /dev/null -w "js-fruit=%{http_code}\n" http://127.0.0.1:8000/mini-game/crazyfruit/rezo-bridge.js'
