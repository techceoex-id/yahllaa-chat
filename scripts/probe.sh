#!/bin/sh
echo "A_berkas=$(find public resources/views -iname "*crazyfruit*" 2>/dev/null | head -8 | tr "\n" " ")"
echo "B_pemanggil=$(grep -rl "wave/game" public resources/views 2>/dev/null | head -6 | tr "\n" " ")"
F=$(grep -rl "wave/game" public resources/views 2>/dev/null | head -1)
echo "C_contoh=$(grep -oE "[\"'\`][^\"'\`]*wave/game[^\"'\`]*" "$F" 2>/dev/null | head -6 | tr "\n" "|")"
echo "D_url=$(grep -rhoE "(https?://[^\"'\` ]*wave/game[^\"'\` ]*)" "$F" 2>/dev/null | head -3 | tr "\n" " ")"
