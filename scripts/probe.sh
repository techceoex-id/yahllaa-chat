#!/bin/sh
echo "A_daftar=$(php artisan route:list 2>/dev/null | grep -i crazyfruit | sed -E 's/ +/ /g' | cut -c1-120 | tr "\n" "|")"
echo "B_mount=$(grep -n "minigame_wallet" -B4 -A2 routes/web.php | cut -c1-110 | tr "\n" "|")"
