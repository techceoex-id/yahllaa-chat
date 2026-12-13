#!/bin/sh
php artisan tinker --execute='
$r = \DB::table("rooms")->whereIn("id",[1,11])->get();
foreach ($r as $x) { $a=(array)$x; echo "ROOM=".json_encode(array_intersect_key($a, array_flip(["id","uid","room_name","name","type","stream_name","stream_room","room_id"])))."\n"; }
echo "KOLOM=".implode(",", array_filter(\Schema::getColumnListing("rooms"), fn($c)=>stripos($c,"stream")!==false||stripos($c,"name")!==false||stripos($c,"livekit")!==false||stripos($c,"utd")!==false))."\n";
' 2>&1 | grep -E "^ROOM=|^KOLOM=" | cut -c1-300
echo "C_dipakai=$(grep -rn "push_stream_data\|sendToStream(" Modules/VoiceRooms/Gifts/Services/GiftLogService.php | head -4 | cut -c1-170 | tr "\n" "|")"
echo "D_gift=$(sed -n '540,575p' Modules/VoiceRooms/Gifts/Services/GiftLogService.php | cut -c1-140 | tr "\n" "|")"
