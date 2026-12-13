#!/bin/sh
php artisan tinker --execute='
$r = \DB::table("rooms")->where("id", 11)->first();
echo "ROOM11=name=[".($r->room_name ?? "")."] status=".($r->room_status ?? "-")." numid=".($r->numid ?? "-")." uid=".($r->uid ?? "-")."\n";
foreach (\DB::table("f_lucky_cashback__rounds")->orderByDesc("id")->limit(5)->get(["id","sender_id","receiver_ids","place_id","cost","multiplier","created_at"]) as $x) {
  echo "RONDE=".$x->id." s".$x->sender_id."->".$x->receiver_ids." room".$x->place_id." ".$x->cost." x".$x->multiplier." ".substr($x->created_at,11,8)."\n";
}
' 2>&1 | grep -E "^ROOM11=|^RONDE=" | cut -c1-300
