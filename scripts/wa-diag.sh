#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
echo "== tabel vip =="; foreach (DB::select("show tables like \"%vip%\"") as $t) { $n=array_values((array)$t)[0]; echo $n." rows=".DB::table($n)->count()."\n"; }
echo "== migrations vip =="; foreach (DB::table("migrations")->where("migration","like","%vip%")->get() as $m) echo $m->migration."\n";
echo "== wares terkait vip di Mall =="; echo "type10=".DB::table("wares")->where("type",10)->count()." type4=".DB::table("wares")->where("type",4)->count()." type6=".DB::table("wares")->where("type",6)->count()."\n";
foreach (DB::table("wares")->whereIn("type",[10])->limit(10)->get(["id","type","name","title"]) as $w) echo "ware ".$w->id." t".$w->type." ".$w->name."\n";
echo "== binlog =="; try { foreach (DB::select("show binary logs") as $b) echo json_encode($b)."\n"; } catch (\Throwable $e) { echo "binlog off: ".substr($e->getMessage(),0,80)."\n"; }
echo "== deploy menimpa? =="; echo "vip_wares dibuat: "; try { echo json_encode(DB::select("select create_time,update_time,table_rows from information_schema.tables where table_schema=database() and table_name in (\"vip_wares\",\"vip_levels\",\"user_vips\")"))."\n"; } catch (\Throwable $e) { echo $e->getMessage()."\n"; }
' 2>&1 | tail -30
