#!/bin/sh
php artisan tinker --execute='
\DB::table("f_vip__privileges")->where("level",7)->where("kind",9)->update(["mode"=>"switch","user_switch"=>1]);
foreach (\DB::table("f_vip__privileges")->where("kind",9)->orderBy("level")->get() as $r) { $a=(array)$r; echo "KICK=lv".$a["level"]." mode=".$a["mode"]." user_switch=".$a["user_switch"]."\n"; }
\Illuminate\Support\Facades\Cache::flush();
echo "CACHE=dibersihkan\n";
' 2>&1 | grep -E "^KICK=|^CACHE=" | cut -c1-160
