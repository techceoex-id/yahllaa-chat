#!/bin/sh
php artisan tinker --execute='
$kol = \Schema::getColumnListing("user_vips");
echo "KOLOM=".implode(",", $kol)."\n";
foreach (\DB::table("user_vips")->orderByDesc("id")->limit(8)->get() as $v) { $a=(array)$v; echo "VIP=".json_encode(array_intersect_key($a, array_flip(["id","user_id","level","status","worn","expires_at","created_at"])))."\n"; }
$tab = collect(\DB::select("show tables"))->map(fn($x)=>array_values((array)$x)[0])->filter(fn($n)=>stripos($n,"privilege")!==false)->values();
echo "TABEL_PRIV=".$tab->implode(",")."\n";
' 2>&1 | grep -E "^KOLOM=|^VIP=|^TABEL_PRIV=" | cut -c1-260
