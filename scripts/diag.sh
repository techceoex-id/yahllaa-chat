#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" sh -c 'f=$(ls -t storage/logs/laravel*.log | head -1); echo "HASIL error coin_game (lengkap):"; grep -n "merged ledger type" "$f" | tail -2 | cut -c1-460; echo "--- pemanggil di modul lucky (signed, hanya dibaca) ---"; grep -rn "idempotency\|coin_game" /app/Modules/LuckyCashback 2>/dev/null | cut -c1-150 | head -8'
echo "DIAG_SELESAI"
