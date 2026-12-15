#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "==FILE:SVC=="
docker exec $C sh -c 'base64 -w0 /app/Modules/LuckyCashback/Services/LuckyCashbackRoundService.php'
echo
echo "==FILE:CTL=="
docker exec $C sh -c 'base64 -w0 /app/Modules/LuckyCashback/Http/Controllers/Api/LuckyCashbackController.php'
echo
echo "==FILE:EVT=="
docker exec $C sh -c 'base64 -w0 /app/Modules/LuckyCashback/Events/LuckyCashbackRoundPlayed.php'
echo
