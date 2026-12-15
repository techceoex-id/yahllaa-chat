#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1; D=/app
echo "== patch pengirim =="
docker exec $C sh -lc "grep -c 'sendToStream_4' /app/Modules/VoiceRooms/Gifts/Lucky/RoomLuckyRegistration.php"
echo "== modul =="
docker exec -w $D $C php artisan module:list 2>&1 | grep -E "Enabled|Disabled"
echo "== ronde terbaru =="
docker exec -w $D $C php artisan tinker --execute="foreach(\DB::table('f_lucky_cashback__rounds')->orderByDesc('id')->limit(6)->get() as \$r){ echo \$r->id.' mult='.\$r->multiplier.' win='.\$r->win.' base='.\$r->base_win.' at='.\$r->created_at.PHP_EOL; }" 2>&1 | tail -7
