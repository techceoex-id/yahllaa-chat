#!/bin/sh
php artisan tinker --execute='
foreach (\DB::table("f_lucky_cashback__rounds")->orderByDesc("id")->limit(5)->get(["id","sender_id","receiver_ids","place_id","place_kind","cost","multiplier","win","created_at"]) as $x) {
  echo "RONDE=".$x->id." s".$x->sender_id."->".$x->receiver_ids." ".$x->place_kind.$x->place_id." ".$x->cost." x".$x->multiplier." win".$x->win." ".substr($x->created_at,11,8)."\n";
}
' 2>&1 | grep -E "^RONDE=" | cut -c1-180
echo "A_kirim=$(grep -n "function sendToStream" -A30 Modules/VoiceRooms/Support/RoomData.php 2>/dev/null | cut -c1-120 | tr "\n" "|")"
echo "B_lain=$(grep -rn "SendCustomCommand" Modules app 2>/dev/null | grep -v RoomLuckyRegistration | head -5 | cut -c1-120 | tr "\n" "|")"
