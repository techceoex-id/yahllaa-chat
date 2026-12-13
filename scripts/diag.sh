#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
docker exec "$C" sh -c 'sed -n "35,120p" Modules/LuckyCashback/Http/Controllers/Api/LuckyCashbackController.php' | sed 's/^/A: /' | cut -c1-170
echo "B_lain=$(docker exec "$C" sh -c 'grep -rln "LuckyCashback\|lucky_cashback" Modules --include=*.php | grep -v "^Modules/LuckyCashback" | head -8 | tr "\n" " "')"
echo "C_event=$(docker exec "$C" sh -c 'grep -rn "broadcast\|pusher\|Channel" Modules/LuckyCashback/Services/LuckyCashbackRoundService.php | head -6 | cut -c1-150')"
echo "DIAG_SELESAI"
