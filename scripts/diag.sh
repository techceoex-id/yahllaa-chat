#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
echo "A_patch=$(docker exec "$C" sh -c 'grep -c "vipColor" /app/Modules/Mall/Providers/MallServiceProvider.php')"
echo "B_roompatch=$(docker exec "$C" sh -c 'grep -c "colored_name" /app/Modules/VoiceRooms/Http/Resources/Api/V1/RoomUserResource.php')"
echo "C_modul_mall=$(docker exec "$C" sh -c 'grep -o "\"mall\":[a-z]*" /app/storage/app/modules_statuses.json | head -1')"
RAW=$(docker exec "$C" php artisan tinker --execute='$u=\App\Models\User::find(1); echo "TK:".$u->createToken("diag")->plainTextToken;' 2>&1)
TOKEN=$(printf '%s' "$RAW" | grep -o 'TK:[^ ]*' | tail -1 | sed 's/^TK://')
cat > /tmp/chk.php <<'PHP'
<?php
$token=$argv[1];
$ctx=stream_context_create(['http'=>['method'=>'GET','timeout'=>25,'ignore_errors'=>true,
  'header'=>"Authorization: Bearer $token\r\nAccept: application/json\r\n"]]);
$b=@file_get_contents('https://api.yahllaachat.my.id/api/profile/get/1',false,$ctx);
$j=json_decode($b,true); $d=$j['data']??[];
$keys=array_keys(is_array($d)?$d:[]);
$pick=array_values(array_filter($keys,fn($k)=>stripos($k,'color')!==false||stripos($k,'frame')!==false||stripos($k,'vip')!==false));
echo "D_key_terkait: ".implode(',',$pick)."\n";
echo "E_semua_key: ".implode(',',array_slice($keys,0,40))."\n";
PHP
docker cp /tmp/chk.php "$C:/tmp/chk.php" >/dev/null 2>&1
docker exec "$C" php /tmp/chk.php "$TOKEN" 2>&1 | grep -E "^[DE]_" | cut -c1-400
echo "DIAG_SELESAI"
