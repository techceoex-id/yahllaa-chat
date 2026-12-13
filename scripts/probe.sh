#!/bin/sh
php artisan tinker --execute='
$t = collect(\DB::select("show tables"))->map(fn($x)=>array_values((array)$x)[0])->filter(fn($n)=>stripos($n,"vip")!==false)->values();
echo "TABEL=".$t->implode(",")."\n";
$tab = $t->first(fn($n)=>stripos($n,"privilege")!==false) ?? "vip_privileges";
echo "PAKAI=".$tab."\n";
$rows = \DB::table($tab)->orderBy("level")->orderBy("kind")->get();
echo "JUMLAH=".$rows->count()."\n";
foreach ($rows as $r) { $a=(array)$r; echo "BARIS=lv".($a["level"]??"?")." kind".($a["kind"]??"?")." ".($a["name"]??"?")." mode=".json_encode($a["mode"]??null)." user_switch=".json_encode($a["user_switch"]??null)."\n"; }
' 2>&1 | grep -E "^TABEL=|^PAKAI=|^JUMLAH=|^BARIS=" | cut -c1-200
