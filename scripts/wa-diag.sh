#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
echo "== pemilik ID ==";
foreach (DB::table("special_id_owners")->orderByDesc("id")->limit(8)->get() as $o) {
  $w = DB::table("special_id_wares")->where("id",$o->ware_id)->value("value");
  $u = DB::table("users")->where("id",$o->user_id)->first(["id","name","special_id"]);
  echo "id=".$o->id." user=".$o->user_id." (".($u->name ?? "?").") ware=".$o->ware_id." nomor=".$w." worn=".$o->worn." first=".($o->first_worn_at ?? "-")." exp=".($o->expires_at ?? "-")." uid_sekarang=".($u->special_id ?? "-")."\n";
}
echo "== users special_id terpakai ==";
foreach (DB::table("users")->whereNotNull("special_id")->where("special_id","!=",0)->limit(8)->get(["id","name","special_id"]) as $u) echo "user=".$u->id." (".$u->name.") special_id=".$u->special_id."\n";
' 2>&1 | tail -20
