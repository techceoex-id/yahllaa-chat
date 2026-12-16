#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
F=/app/app/Http/Controllers/MiniGameWallet2Controller.php
STAMP=$(date +%Y%m%d%H%M)
docker exec $C sh -c "cp $F $F.bak-$STAMP && echo backup-ok"
docker exec $C php -r '
$f="/app/app/Http/Controllers/MiniGameWallet2Controller.php"; $c=file_get_contents($f);
$lama="        \$amount = (int) \$request->input(\x27betAmount\x27, 0);\n        \$type = (int) \$request->input(\x27type\x27, 0);";
$baru="        \$amount = (int) \$request->input(\x27betAmount\x27, 0);\n        if (\$amount <= 0) \$amount = (int) \$request->input(\x27winAmount\x27, 0);\n        if (\$amount <= 0) \$amount = (int) \$request->input(\x27amount\x27, 0);\n        \$type = (int) \$request->input(\x27type\x27, 0);\n        // permainan kadang mengirim kemenangan tanpa type: angka kemenangan berarti saldo bertambah\n        if (\$type === 0 && (int) \$request->input(\x27winAmount\x27, 0) > 0) \$type = 2;";
if (strpos($c,\$baru)!==false) { echo "sudah dipatch\n"; }
elseif (strpos($c,\$lama)!==false) { file_put_contents($f, str_replace(\$lama,\$baru,\$c)); echo "patch fruit: ok\n"; }
else { echo "patch fruit: pola tak ketemu\n"; }
'
docker exec $C php -l $F
docker exec $C sh -c "grep -nE 'winAmount|amount\x27, 0' $F | cut -c1-140 | head -6"
docker exec $C php artisan octane:reload >/dev/null 2>&1 || docker restart $C >/dev/null 2>&1
sleep 8
echo "== modul =="
docker exec $C php artisan module:list 2>/dev/null | grep -c "\[Enabled\]"
echo "== uji endpoint =="
docker exec $C sh -c 'curl -s -o /dev/null -w "settings=%{http_code} " http://127.0.0.1:8000/api/mini-game/settings; curl -s -o /dev/null -w "submit=%{http_code} " -X POST http://127.0.0.1:8000/api/mini-game/crazyfruit/wave/game/submitFlow; curl -s -o /dev/null -w "bet=%{http_code}\n" -X POST http://127.0.0.1:8000/api/mini-game/greedy-wallet/api/bet'
