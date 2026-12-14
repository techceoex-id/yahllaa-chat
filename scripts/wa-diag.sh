#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1; D=/app
echo "== file yang menyebut instagram =="
docker exec "$C" sh -lc "grep -ril instagram $D/app $D/routes $D/config $D/resources 2>/dev/null | head -25"
echo "== route instagram =="
docker exec -w "$D" "$C" php artisan route:list --path=instagram 2>&1 | head -20
echo "== teks error di kode =="
docker exec "$C" sh -lc "grep -rn 'Sistem Tidak Tersedia' $D/app $D/routes $D/lang $D/resources 2>/dev/null | head -10"
echo "== log terbaru soal instagram =="
docker exec "$C" sh -lc "grep -i instagram $D/storage/logs/laravel.log 2>/dev/null | tail -8 | cut -c1-300"
echo "== log error terakhir =="
docker exec "$C" sh -lc "tail -40 $D/storage/logs/laravel.log 2>/dev/null | cut -c1-220"
