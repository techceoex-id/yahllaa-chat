#!/bin/sh
echo "A_hit=$(grep -rln "lucky_cashback_round" Modules/LuckyCashback 2>/dev/null | head -5 | tr "\n" " ")"
F=$(grep -rln "lucky_cashback_round" Modules/LuckyCashback 2>/dev/null | head -1)
echo "B_file=$F"
[ -n "$F" ] && grep -n "lucky_cashback_round" -B8 -A18 "$F" | cut -c1-170 | tr "\n" "|"
