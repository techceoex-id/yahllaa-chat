#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
echo "A_cache_route=$(docker exec "$C" sh -c 'ls /app/bootstrap/cache/ | grep -i route | tr "\n" " "')"
echo "B_room_sebelum=$(docker exec "$C" php artisan route:list --json 2>/dev/null | grep -c "api.*rooms")"
docker exec "$C" php artisan route:clear >/dev/null 2>&1
docker exec "$C" php artisan config:clear >/dev/null 2>&1
docker exec "$C" php artisan cache:clear >/dev/null 2>&1
echo "C_room_sesudah=$(docker exec "$C" php artisan route:list --json 2>/dev/null | grep -c "api.*rooms")"
docker exec "$C" php artisan tinker --execute='
$u=\App\Models\User::find(1);
$v=\Modules\Vip\Services\VipService::active($u);
echo "D_vip: ".(is_array($v)?("level=".$v["level"]." worn=".$v["is_worn"]):"tidak ada")."\n";
echo "E_switch=".(\Modules\Vip\Services\VipService::privilegeHas($u,18)?"on":"off")." warna=[".(\Modules\Vip\Services\VipService::privilegeColor($u)??"")."]\n";
' 2>&1 | grep -E "^[DE]_" | cut -c1-200
echo "DIAG_SELESAI"
