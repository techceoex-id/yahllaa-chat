#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" sh -c 'cat > /tmp/ann2.php <<"P"
<?php
require "/app/vendor/autoload.php";
$app = require "/app/bootstrap/app.php";
$app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();
app()->register(\Modules\VoiceRooms\Providers\VoiceRoomsServiceProvider::class);
\Modules\VoiceRooms\Gifts\Support\RoomGiftContext::register();
use App\Support\FeatureCalls;
echo "HASIL announce setelah boot penuh:".PHP_EOL;
foreach (["room_audio","room_live"] as $k) {
  $n = "lucky_cashback.announce.$k";
  echo "  $n: ".(isset(FeatureCalls::registered()[$n]) ? "terdaftar (pemilik: ".FeatureCalls::registered()[$n].")" : "BELUM").PHP_EOL;
}
echo "  fungsi siaran ada: ".(method_exists(\Modules\VoiceRooms\Gifts\Lucky\RoomLuckyRegistration::class,"announceCashbackRound") ? "ya" : "tidak").PHP_EOL;
P
php /tmp/ann2.php 2>&1 | head -8'
echo "DIAG_SELESAI"
