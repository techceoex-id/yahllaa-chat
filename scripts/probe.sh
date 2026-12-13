#!/bin/sh
echo "A_berkas=$(grep -rln "lucky_cashback_round" Modules app 2>/dev/null | head -5 | tr "\n" " ")"
F=$(grep -rln "lucky_cashback_round" Modules 2>/dev/null | head -1)
echo "B_kode=$(grep -n "lucky_cashback_round" -B12 -A18 "$F" 2>/dev/null | cut -c1-130 | tr "\n" "|")"
