#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "A_berkas=$(docker exec "$C" sh -c 'find Modules/LuckyCashback -name "*.php" | head -40 | tr "\n" " "')"
echo "B_broadcast=$(docker exec "$C" sh -c 'grep -rln "broadcast\|trigger\|pusher\|Pusher" Modules/LuckyCashback | tr "\n" " "')"
echo "C_kirim=$(docker exec "$C" sh -c 'grep -rn "function send\|function gift\|function throw" Modules/LuckyCashback --include=*.php | head -8 | cut -c1-160')"
echo "DIAG_SELESAI"
