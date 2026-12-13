#!/bin/sh
php artisan tinker --execute='
foreach (\DB::table("user_vips")->orderByDesc("id")->limit(8)->get() as $v) {
  $u = \DB::table("users")->where("id",$v->user_id)->first(["id","name"]);
  echo "VIP=uid".$v->user_id." ".($u->name??"?")." level_id".$v->level_id." aktif".$v->active." exp".substr((string)$v->expires_at,0,10)." sumber".$v->source."\n";
}
echo "LEVELS=".json_encode(\DB::table("vip_levels")->orderBy("id")->get(["id","level","name"])->map(fn($x)=>$x->id."=lv".$x->level)->all())."\n";
$cols = \Schema::getColumnListing("f_vip__privileges");
echo "KOLOM_PRIV=".implode(",", $cols)."\n";
$tabs = collect(\DB::select("show tables"))->map(fn($x)=>array_values((array)$x)[0])->filter(fn($n)=>stripos($n,"switch")!==false||stripos($n,"user_priv")!==false||stripos($n,"vip")!==false)->values();
echo "TABEL=".$tabs->implode(",")."\n";
' 2>&1 | grep -E "^VIP=|^LEVELS=|^KOLOM_PRIV=|^TABEL=" | cut -c1-400
