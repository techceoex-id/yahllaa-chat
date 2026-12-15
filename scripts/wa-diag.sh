#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1; D=/app
echo "== affordable =="
docker exec $C sh -lc "sed -n '177,205p' /app/Modules/LuckyCashback/Support/CashbackCurve.php | cut -c1-140" 2>&1
echo "== saldo pool =="
docker exec -w $D $C php artisan tinker --execute="echo json_encode([settings()->get('lucky_cashback_pool'), settings()->get('lucky_cashback_pool_balance'), settings()->get('lucky_cashback_return_percent')]);" 2>&1 | tail -2
