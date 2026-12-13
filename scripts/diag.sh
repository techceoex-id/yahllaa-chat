#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "A_job=$(docker exec "$C" sh -c 'sed -n "100,145p" Modules/VoiceRooms/Jobs/SendRoomDataJob.php | cut -c1-160' | tr "\n" "|")"
echo "B_alasan=$(docker exec "$C" php artisan tinker --execute='$rows=\DB::table("failed_jobs")->orderByDesc("id")->limit(12)->pluck("exception"); foreach($rows as $e){ if(preg_match("/reasons=([^ ]+)/",$e,$m)) echo $m[1]." "; } echo "\n";' 2>&1 | tail -1)"
echo "C_1024=$(docker exec "$C" sh -c 'sed -n "540,575p" Modules/VoiceRooms/Gifts/Services/GiftLogService.php | cut -c1-160' | tr "\n" "|")"
echo "DIAG_SELESAI"
