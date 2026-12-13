#!/bin/sh
echo "A_api=$(grep -c "minigame_wallet" routes/api.php)"
echo "B_awal=$(head -20 routes/minigame_wallet.php | tr "\n" "|" | cut -c1-500)"
echo "C_cek=$(php -r 'require "vendor/autoload.php";' 2>&1 | head -2)"
