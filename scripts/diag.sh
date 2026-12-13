#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "A_list=$(docker exec "$C" php artisan route:list --json 2>/dev/null | python3 -c "import json,sys; rs=json.load(sys.stdin); [print(r['method'],r['uri']) for r in rs if 'crazyfruit' in r['uri']]" 2>/dev/null | head -8 | tr "\n" "|")"
echo "B_grup=$(docker exec "$C" sh -c 'sed -n "1,40p" routes/minigame_wallet.php | grep -nE "prefix|middleware|Route::group" | cut -c1-140' | tr "\n" "|")"
echo "C_fungsi=$(docker exec "$C" sh -c 'grep -n "function cfPola\|function cfRonde\|function cfUserInfo\|function cfSubmitFlow" Modules/*/Http/Controllers/*.php app/Http/Controllers/*.php 2>/dev/null | head -6 | cut -c1-140' | tr "\n" "|")"
echo "DIAG_SELESAI"
