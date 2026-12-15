#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
$cols = collect(DB::select("SHOW COLUMNS FROM users"))->pluck("Field")->filter(fn ($c) => str_contains($c, "special") || str_contains($c, "id_"))->values()->all();
echo "kolom users mirip: ".implode(",", $cols)."\n";
echo "== owners ==\n";
foreach (DB::table("special_id_owners")->orderByDesc("id")->limit(8)->get() as $o) {
  $w = DB::table("special_id_wares")->where("id",$o->ware_id)->value("value");
  $n = DB::table("users")->where("id",$o->user_id)->value("name");
  echo "id=".$o->id." user=".$o->user_id." (".($n ?? "?").") ware=".$o->ware_id." nomor=".$w." worn=".$o->worn." first=".($o->first_worn_at ?? "-")." exp=".($o->expires_at ?? "-")."\n";
}
' 2>&1 | tail -14
