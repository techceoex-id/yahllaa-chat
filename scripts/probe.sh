#!/bin/sh
echo "A_cfg=$(php artisan tinker --execute='echo json_encode(["engine"=>config("voice_rooms.stream.driver"), "url"=>substr((string)config("voice_rooms.stream.url"),0,40), "retries"=>config("voice_rooms.stream.send_data_retries"), "timeout"=>config("voice_rooms.stream.send_data_timeout_seconds")]);' 2>&1 | tail -1)"
D=$(date +%F)
echo "B_log=$(grep -h "send-data\|send_data\|PushStreamDataJob\|50012\|stream.*fail\|streamRequest" storage/logs/laravel-$D.log 2>/dev/null | tail -6 | cut -c1-260 | tr "\n" "|")"
echo "C_hit=$(grep -c "send-data" storage/logs/laravel-$D.log 2>/dev/null)"
echo "D_ctx=$(grep -n "function streamRequest" -A40 Modules/VoiceRooms/Services/UtdStreamEngine.php | grep -n "Log::\|outcome\|status" | head -10 | cut -c1-150 | tr "\n" "|")"
