#!/bin/sh
php artisan tinker --execute='
foreach (\DB::table("f_lucky_cashback__rounds")->orderByDesc("id")->limit(6)->get(["id","sender_id","receiver_ids","place_id","cost","multiplier","created_at"]) as $x) {
  echo "RONDE=".$x->id." s".$x->sender_id."->".$x->receiver_ids." room".$x->place_id." ".$x->cost." x".$x->multiplier." ".substr($x->created_at,11,8)."\n";
}
$lain = \DB::table("f_lucky_cashback__rounds")->where("created_at",">=",now()->startOfDay())->get(["sender_id","receiver_ids"]);
$n=0; foreach ($lain as $r) { $ids = json_decode($r->receiver_ids, true) ?: []; foreach ($ids as $id) { if ((int)$id !== (int)$r->sender_id) { $n++; break; } } }
echo "HARI_INI=".$lain->count()." lintas_akun=".$n."\n";
echo "GAGAL=".\DB::table("failed_jobs")->where("failed_at",">=",now()->startOfDay())->count()."\n";
' 2>&1 | grep -E "^RONDE=|^HARI_INI=|^GAGAL=" | cut -c1-200
D=$(date +%F)
echo "LOG_LUCKY=$(grep -hi "lucky" storage/logs/laravel-$D.log 2>/dev/null | tail -4 | cut -c1-190 | tr "\n" "|")"
echo "LOG_ERROR=$(grep -hi "ERROR" storage/logs/laravel-$D.log 2>/dev/null | tail -3 | cut -c1-190 | tr "\n" "|")"
