#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" sh -c 'f=/app/Modules/Vip/Admin/VipWareController.php; echo "HASIL cek panel warna:"; echo "  nullable: $(grep -c "rules(\[.nullable.\])" $f) kotak"; echo "  wajib khusus chat_color: $(grep -c "Chat Color wajib punya minimal satu warna" $f)"; php -l $f | tail -1'
echo "DIAG_SELESAI"
