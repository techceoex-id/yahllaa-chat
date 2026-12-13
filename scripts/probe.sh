#!/bin/sh
php artisan tinker --execute='
$kol = array_filter(\Schema::getColumnListing("users"), fn($c)=>stripos($c,"version")!==false||stripos($c,"build")!==false||stripos($c,"device")!==false||stripos($c,"platform")!==false);
echo "KOLOM_USERS=".implode(",", $kol)."\n";
$tab = collect(\DB::select("show tables"))->map(fn($x)=>array_values((array)$x)[0])->filter(fn($n)=>stripos($n,"device")!==false||stripos($n,"version")!==false||stripos($n,"login")!==false)->values();
echo "TABEL=".$tab->implode(",")."\n";
if ($tab->contains("user_devices")) {
  foreach (\DB::table("user_devices")->whereIn("user_id",[1,4,21])->orderByDesc("updated_at")->limit(8)->get() as $d) { $a=(array)$d; echo "DEV=".json_encode(array_intersect_key($a, array_flip(["user_id","app_version","version","build","platform","updated_at"])))."\n"; }
}
' 2>&1 | grep -E "^KOLOM_USERS=|^TABEL=|^DEV=" | cut -c1-300
