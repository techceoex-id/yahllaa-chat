#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
echo "wares total=".DB::table("wares")->count()."\n";
foreach (DB::table("wares")->select("type",DB::raw("count(*) c"))->groupBy("type")->orderBy("type")->get() as $r) echo " type".$r->type."=".$r->c;
echo "\n";
echo "== tabel log ==";
foreach (DB::select("show tables") as $t) { $n=array_values((array)$t)[0]; if (preg_match("/log|history|activit|audit/i",$n)) echo $n." rows=".DB::table($n)->count()."\n"; }
echo "== vip_levels isi ==";
foreach (DB::table("vip_levels")->orderBy("number")->get() as $l) echo $l->id." n".$l->number." name=".$l->name." img=".substr((string)$l->image,0,40)." bg=".substr((string)$l->background,0,30)." gold=".substr((string)$l->color_gold,0,20)."\n";
' 2>&1 | tail -30
