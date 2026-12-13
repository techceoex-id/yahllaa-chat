#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan tinker --execute='
$row = \Modules\Vip\Services\VipService::grant(1, 7, 3650, "admin");
\Modules\Vip\Services\VipService::wear(\App\Models\User::find(1), 7);
\Modules\Vip\Services\VipService::setSwitch(\App\Models\User::find(1), 18, true, 7);
$u=\App\Models\User::find(1);
$v=\Modules\Vip\Services\VipService::active($u);
echo "A_vip_pulih: ".(is_array($v)?("level=".$v["level"]." worn=".$v["is_worn"]):"gagal")."\n";
echo "B_warna: [".(\Modules\Vip\Services\VipService::privilegeColor($u)??"")."] switch=".(\Modules\Vip\Services\VipService::privilegeHas($u,18)?"on":"off")."\n";
' 2>&1 | grep -E "^[AB]_" | cut -c1-220
echo "C_route_vr=$(docker exec "$C" php artisan route:list --json 2>/dev/null | grep -c "VoiceRooms")"
echo "D_log=$(docker exec "$C" sh -c 'tail -40 /app/storage/logs/laravel.log 2>/dev/null | grep -iE "voice|module|signature|error" | tail -2 | tr "\n" "|"' | cut -c1-300)"
echo "E_featurejson=$(docker exec "$C" sh -c 'head -c 300 /app/Modules/VoiceRooms/feature.json 2>/dev/null | tr -d "\n"')"
echo "DIAG_SELESAI"
