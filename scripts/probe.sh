#!/bin/sh
echo "A_rute=$(php artisan route:list 2>/dev/null | grep -i crazyfruit | head -6 | sed -E 's/ +/ /g' | cut -c1-90 | tr "\n" "|")"
php artisan octane:reload >/dev/null 2>&1; echo "B_reload=selesai"
for u in $(php artisan route:list 2>/dev/null | grep -i crazyfruit | grep -oE "/api[^ ]*" | head -4); do
  echo "C_cek=$u -> $(curl -s -o /dev/null -w "%{http_code}" "http://127.0.0.1:8000$u")"
done
echo "D_kirim=$(php artisan tinker --execute='
$r = \Modules\VoiceRooms\Support\RoomData::sendToStream("SendCustomCommand", 11, 21, json_encode(["messageContent"=>["message"=>"lucky_cashback_round","senderId"=>"1","round"=>["cost"=>10000,"multiplier"=>3]]]));
echo "hasil=".json_encode($r);' 2>&1 | grep "^hasil=" | cut -c1-220)"
