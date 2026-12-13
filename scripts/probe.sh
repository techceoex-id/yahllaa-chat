#!/bin/sh
echo "A_guard=$(grep -c "kickProtected" Modules/VoiceRooms/Http/Controllers/Api/V1/RoomMembersController.php 2>/dev/null)"
echo "B_berkas=$(ls Modules/VoiceRooms/Http/Controllers/Api/V1/ | tr "\n" " ")"
echo "C_mic=$(grep -rn "function kickMicrophone" -A25 Modules/VoiceRooms/Http/Controllers/Api/V1/*.php 2>/dev/null | grep -E "function kickMicrophone|kickProtected|banProtected|apiResponse" | head -6 | cut -c1-140 | tr "\n" "|")"
echo "D_status=$(php artisan tinker --execute='$s=json_decode(file_get_contents(storage_path("app/modules_statuses.json")),true); echo "voice_rooms=".json_encode($s["voice_rooms"]??"tidak ada")."\n";' 2>&1 | tail -1)"
