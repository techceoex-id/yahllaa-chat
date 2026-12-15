#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
echo "== tabel yang mengandung vip ==\n";
foreach (DB::select("show tables") as $t) { $n=array_values((array)$t)[0]; if (preg_match("/vip/i",$n)) { echo $n." rows=".DB::table($n)->count()."\n"; } }
' 2>&1 | tail -30
echo "== isi tabel vip lama =="
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
foreach (DB::select("show tables") as $t) { $n=array_values((array)$t)[0];
  if (preg_match("/vip/i",$n) && !in_array($n,["vip_levels","vip_wares","user_vips"]) && DB::table($n)->count()>0) {
    echo "### ".$n." kolom: ".implode(",", DB::getSchemaBuilder()->getColumnListing($n))."\n";
    foreach (DB::table($n)->limit(4)->get() as $r) echo substr(json_encode($r, JSON_UNESCAPED_SLASHES),0,420)."\n";
  } }
' 2>&1 | tail -40
echo "== modul Vip lama =="
docker exec $C sh -lc 'ls /app/Modules/Vip /app/Modules/Vip/Database/Migrations 2>/dev/null | head -30'
