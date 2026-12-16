#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
F=/app/app/Http/Controllers/MiniGameWallet2Controller.php
docker exec $C sed -n '330,525p' "$F" | cut -c1-190
