#!/bin/sh
php artisan tinker --execute='
foreach ([1,21] as $uid) {
  $rows = \DB::table("f_vip__bag")->where("user_id", $uid)->orderBy("level")->get(["id","level","is_worn","switches","expires_at"]);
  foreach ($rows as $r) {
    echo "UID $uid level ".$r->level." worn=".$r->is_worn." exp=".$r->expires_at." sw=".substr((string) $r->switches,0,300)."\n";
  }
}
$defs = \DB::table("f_vip__privileges")->where("level", 7)->get(["kind","name","mode","user_switch"]);
foreach ($defs as $d) { echo "DEF kind=".$d->kind." ".$d->name." mode=".$d->mode." user_switch=".$d->user_switch."\n"; }
' 2>&1 | grep -E "^UID |^DEF |error" | cut -c1-420
