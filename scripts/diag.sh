#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "A_played=$(docker exec "$C" sh -c 'cat Modules/LuckyCashback/Services/PlayedRound.php' | sed "s/^/A: /" | cut -c1-170 | head -70)"
echo "DIAG_SELESAI"
