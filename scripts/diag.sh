#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" sh -c 'cat > /tmp/ann.php <<"P"
<?php
require "/app/vendor/autoload.php";
$app = require "/app/bootstrap/app.php";
$app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();
use App\Support\FeatureCalls;
echo "HASIL announce terdaftar:".PHP_EOL;
foreach (["room_audio","room_live"] as $k) {
  echo "  lucky_cashback.announce.$k: ".(FeatureCalls::has("lucky_cashback.announce.$k") ? "TERDAFTAR" : "BELUM").PHP_EOL;
}
echo "  file di server: ".(str_contains((string) @file_get_contents("/app/Modules/VoiceRooms/Gifts/Lucky/RoomLuckyRegistration.php"), "announceCashbackRound") ? "versi baru" : "versi lama").PHP_EOL;
P
php /tmp/ann.php 2>&1 | head -6'
echo "DIAG_SELESAI"
