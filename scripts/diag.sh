#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "A_env=$(docker exec "$C" sh -c 'grep -E "^LOG_" .env | tr "\n" " "')"
echo "B_kirim=$(docker exec "$C" php artisan tinker --execute='$r=\Modules\VoiceRooms\Support\RoomData::sendToStream("SendCustomCommand", 11, 1, json_encode(["messageContent"=>["message"=>"lucky_cashback_round","senderId"=>"1","round"=>["test"=>true]]])); echo "hasil=".json_encode($r)."\n";' 2>&1 | grep -E "^hasil=" | cut -c1-300)"
L=storage/logs/laravel-2026-12-13.log
echo "C_log=$(docker exec "$C" sh -c "tail -5 $L" | cut -c1-220 | tr "\n" "|")"
echo "DIAG_SELESAI"
