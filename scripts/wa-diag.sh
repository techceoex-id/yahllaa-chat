#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
echo "== kolom wares ==\n"; echo implode(",", DB::getSchemaBuilder()->getColumnListing("wares"))."\n";
echo "== wares per type ==\n";
foreach (DB::table("wares")->select("type",DB::raw("count(*) c"),DB::raw("sum(enable=1) e"))->groupBy("type")->orderBy("type")->get() as $r) echo "type".$r->type." total=".$r->c." aktif=".$r->e."\n";
echo "== wares yang tampak VIP (nama/judul) ==\n";
foreach (DB::table("wares")->where(function($q){$q->where("name","like","%vip%")->orWhere("title","like","%vip%");})->orderBy("type")->limit(60)->get(["id","type","name","title","enable"]) as $w) echo $w->id." t".$w->type." en".$w->enable." ".$w->name." | ".$w->title."\n";
echo "== kolom vip di wares? ==\n";
foreach (DB::getSchemaBuilder()->getColumnListing("wares") as $c) if (stripos($c,"vip")!==false) echo $c."\n";
' 2>&1 | tail -80
