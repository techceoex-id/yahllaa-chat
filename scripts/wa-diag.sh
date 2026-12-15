#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== store types di panel =="
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
foreach (DB::select("show tables") as $t) { $n=array_values((array)$t)[0]; if (preg_match("/type/i",$n) && DB::getSchemaBuilder()->hasColumn($n,"id")) {
  $cols=DB::getSchemaBuilder()->getColumnListing($n);
  if (in_array("type",$cols) || in_array("ware_type",$cols)) { echo "### ".$n."\n"; foreach (DB::table($n)->limit(20)->get() as $r) echo substr(json_encode($r,JSON_UNESCAPED_SLASHES),0,200)."\n"; }
}}
' 2>&1 | tail -24
echo "== item mall tipe 25 =="
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
$t = DB::table("mall_wares")->where("type",25)->get();
echo "tipe25 items=".count($t)."\n";
foreach ($t->take(5) as $r) echo "id=".$r->id." cat=".($r->category_id ?? "-")." name=".($r->name ?? "-")."\n";
' 2>&1 | tail -8
