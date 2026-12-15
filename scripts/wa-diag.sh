#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== kunci settings cashback =="
docker exec $C sh -lc "grep -o '\"lucky_cashback_[a-z_]*\": *[^,}]*' /app/storage/app/settings.json | head -18" 2>&1
echo "== aksi pool di panel =="
docker exec $C sh -lc "grep -n 'pool' /app/Modules/LuckyCashback/Http/Controllers/Web/LuckyCashbackSettingsController.php | head -10 | cut -c1-140" 2>&1
