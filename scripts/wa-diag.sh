#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== cari proyek flutter di vps =="
docker exec "$C" sh -lc "ls -d /app/../*flutter* /app/../*appgo* /root/*appgo* 2>/dev/null | head; ls / | head -20"
echo "== cari teks Sistem Tidak Tersedia di seluruh /app =="
docker exec "$C" sh -lc "grep -rn 'Sistem Tidak Tersedia' /app --include=*.php --include=*.json --include=*.dart 2>/dev/null | head -5"
echo "== cari kata instagram di json bahasa =="
docker exec "$C" sh -lc "grep -rln -i instagram /app/lang /app/resources/lang /app/database 2>/dev/null | head -10"
echo "== tabel/kolom instagram =="
docker exec -w /app "$C" php artisan tinker --execute="try{ \$c=DB::select('SHOW COLUMNS FROM users LIKE \"%insta%\"'); echo json_encode(\$c); }catch(\Throwable \$e){ echo 'err '.\$e->getMessage(); }" 2>&1 | tail -3
