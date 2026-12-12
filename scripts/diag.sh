#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" sh -c 'echo "HASIL announce:"; sed -n "245,290p" /app/Modules/LuckyCashback/Services/LuckyCashbackRoundService.php | cut -c1-200; echo "--- penjawab announce.<kind> ---"; grep -rn "lucky_cashback.announce" /app --include=*.php 2>/dev/null | grep -v "/Tests/" | grep -v "LuckyCashbackRoundService" | cut -c1-200 | head -8'
echo "DIAG_SELESAI"
