#!/bin/sh
php artisan tinker --execute='
$u = \DB::table("users")->where("phone","like","%85282656572%")->orWhere("phone","like","%6285282656572%")->first(["id","name","phone"]);
echo "USER=".json_encode($u)."\n";
if ($u) {
  $rows = \DB::table("f_vip__bag")->where("user_id", $u->id)->orderBy("level")->get(["level","is_worn","switches","expires_at"]);
  foreach ($rows as $r) echo "BAG uid=".$u->id." level=".$r->level." worn=".$r->is_worn." sw=".substr((string)$r->switches,0,300)."\n";
  $page = \Modules\Vip\Services\VipService::page(\App\Models\User::find($u->id));
  foreach ($page["levels"] as $lv) {
    if (! $lv["worn"]) continue;
    $on = []; foreach ($lv["privileges"] as $p) { $on[] = $p["kind"]."=".($p["on"] ? "1" : "0"); }
    echo "PAGE level=".$lv["level"]." worn=1 on=".implode(",", $on)."\n";
  }
  echo "ACTIVE=".json_encode(\Modules\Vip\Services\VipService::active(\App\Models\User::find($u->id)) ? ["level"=>\Modules\Vip\Services\VipService::active(\App\Models\User::find($u->id))["level"]] : null)."\n";
}
' 2>&1 | grep -E "^USER=|^BAG |^PAGE |^ACTIVE=|error" | cut -c1-450
