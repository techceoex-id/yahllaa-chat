#!/bin/sh
echo "A_kirim=$(sed -n '155,180p' Modules/LuckyCashback/Services/LuckyCashbackRoundService.php | cut -c1-130 | tr "\n" "|")"
echo "B_isi=$(sed -n '250,290p' Modules/LuckyCashback/Services/LuckyCashbackRoundService.php | cut -c1-130 | tr "\n" "|")"
