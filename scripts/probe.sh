#!/bin/sh
echo "A_kode=$(sed -n '250,300p' Modules/LuckyCashback/Services/LuckyCashbackRoundService.php | cut -c1-160 | tr "\n" "|")"
echo "B_daftar=$(grep -rn "lucky_cashback.announce" Modules --include=*.php 2>/dev/null | head -6 | cut -c1-160 | tr "\n" "|")"
