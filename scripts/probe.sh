#!/bin/sh
php artisan tinker --execute='
$eng = app(\Modules\VoiceRooms\Contracts\StreamEngine::class);
foreach ([1,2,3,4,5,6,7,8,9,10,11,12] as $id) {
  $p = $eng->getParticipant((string)$id, "1");
  $m = is_array($p) ? ($p["code"] ?? ($p["identity"] ?? "ada")) : json_encode($p);
  $out = null;
  $eng->streamSendData((string)$id, json_encode(["Action"=>"SendCustomCommand","MessageContent"=>json_encode(["messageContent"=>["message"=>"uji_diag"]])]), null, $out);
  echo "ROOM".$id."=".json_encode($out)." partisipan=".$m."\n";
}
' 2>&1 | grep -E "^ROOM[0-9]+=" | cut -c1-200
