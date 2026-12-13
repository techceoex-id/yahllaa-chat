#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "A_catch=$(docker exec "$C" sh -c 'sed -n "275,292p" Modules/LuckyCashback/Services/LuckyCashbackRoundService.php | cut -c1-170' | tr "\n" "|")"
echo "B_sig=$(docker exec "$C" sh -c 'grep -n "function call" -A6 app/Support/FeatureCalls.php | head -12 | cut -c1-150' | tr "\n" "|")"
echo "C_log=$(docker exec "$C" sh -c 'ls -la storage/logs/ | tail -3' | tr "\n" "|")"
echo "D_err=$(docker exec "$C" sh -c 'grep -icE "announce|lucky_cashback" storage/logs/laravel.log' )"
echo "DIAG_SELESAI"
