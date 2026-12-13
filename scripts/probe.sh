#!/bin/sh
php artisan tinker --execute='
$eng = app(\Modules\VoiceRooms\Contracts\StreamEngine::class);
foreach (["1","room_audio1","room_1"] as $nama) {
  $out = null;
  $res = $eng->streamSendData($nama, json_encode(["Action"=>"SendCustomCommand","MessageContent"=>json_encode(["messageContent"=>["message"=>"uji_diag"]])]), null, $out);
  echo "KIRIM=".$nama." -> ".json_encode($out)."\n";
}
echo "PARTISIPAN=".json_encode($eng->getParticipant("1","1"))."\n";
' 2>&1 | grep -E "^KIRIM=|^PARTISIPAN=|Error|Exception" | cut -c1-320
echo "A_nama=$(grep -rn "room_name\|roomName\|streamName" Modules/VoiceRooms/Support/RoomData.php | head -5 | cut -c1-140 | tr "\n" "|")"
echo "B_dipakai=$(grep -rn "rooms.push_stream_data\|PushStreamDataJob(" Modules --include=*.php | head -6 | cut -c1-150 | tr "\n" "|")"
