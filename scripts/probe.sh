#!/bin/sh
php artisan tinker --execute='
$rows = \DB::table("f_vip__bag")->orderBy("user_id")->orderBy("level")->limit(40)->get(["user_id","level","is_worn","switches"]);
foreach ($rows as $r) echo "BAG uid=".$r->user_id." lv=".$r->level." worn=".$r->is_worn." sw=".substr((string)$r->switches,0,260)."\n";
echo "COLS=".implode(",", \Schema::getColumnListing("users"))."\n";
' 2>&1 | grep -E "^BAG |^COLS=|Fatal|error" | cut -c1-420
