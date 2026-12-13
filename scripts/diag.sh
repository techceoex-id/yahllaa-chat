#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "A_mic=$(docker exec "$C" php artisan tinker --execute='foreach(\DB::table("room_microphones")->select("room_id",\DB::raw("count(*) c"))->where("user_id",">",0)->groupBy("room_id")->orderByDesc("c")->limit(3)->get() as $r){echo $r->room_id.":".$r->c." ";} echo "\n";' 2>&1 | tail -1)"
echo "B_kirim=$(docker exec "$C" php artisan tinker --execute='
$room = \DB::table("room_microphones")->where("user_id",">",0)->orderByDesc("id")->value("room_id");
$uid  = (int) \DB::table("room_microphones")->where("room_id",$room)->where("user_id",">",0)->value("user_id");
$r = \Modules\VoiceRooms\Support\RoomData::sendToStream("SendCustomCommand", (int)$room, $uid, json_encode(["messageContent"=>["message"=>"lucky_cashback_round","senderId"=>(string)$uid,"round"=>["test"=>true]]]));
echo "room=".$room." uid=".$uid." hasil=".json_encode($r)."\n";' 2>&1 | grep -E "^room=" | cut -c1-300)"
echo "DIAG_SELESAI"
