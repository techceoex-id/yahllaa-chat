#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "A_kode=$(docker exec "$C" sh -c 'grep -c "lower = 1" Modules/Vip/Services/VipService.php')"
echo "B_tabel=$(docker exec "$C" sh -c 'grep -rn "protected \$table" Modules/Vip/Models/VipBagItem.php | head -2' | tr "\n" " ")"
echo "C_log=$(docker exec "$C" sh -c 'grep -iE "lucky_cashback_round|lucky send|lucky:" storage/logs/laravel.log | tail -3' | cut -c1-200 | tr "\n" "|")"
echo "DIAG_SELESAI"
