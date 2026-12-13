#!/bin/sh
php artisan tinker --execute='
foreach (\DB::table("f_lucky_cashback__rounds")->where("multiplier",">",0)->orderByDesc("id")->limit(3)->get(["id","sender_id","receiver_ids","place_id","place_kind","cost","multiplier","win","created_at"]) as $x) {
  echo "RONDE=".$x->id." s".$x->sender_id."->".$x->receiver_ids." ".$x->place_kind.$x->place_id." ".$x->cost." x".$x->multiplier." win".$x->win." ".substr($x->created_at,11,8)."\n";
}
echo "KUNCI=".json_encode(array_keys((array)\App\Models\User::find(1)?->only(["id"])))."\n";
' 2>&1 | grep -E "^RONDE=|^KUNCI=" | cut -c1-200
D=$(date +%F)
echo "L1=$(grep -h "announcement failed\|push_stream\|stream" storage/logs/laravel-$D.log 2>/dev/null | tail -4 | cut -c1-230 | tr "\n" "|")"
echo "L2=$(grep -n "rooms.push_stream_data" -r Modules --include=*.php 2>/dev/null | head -3 | cut -c1-140 | tr "\n" "|")"
F=$(grep -rln "rooms.push_stream_data" Modules --include=*.php | grep -v RoomData | head -1)
echo "L3=$F"
echo "L4=$(grep -n "push_stream_data" -A28 "$F" 2>/dev/null | cut -c1-130 | tr "\n" "|")"
