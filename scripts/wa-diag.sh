#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== status modul Vip & VipCenter =="
docker exec $C php artisan module:list 2>&1 | grep -E "Vip"
echo "== feature.json / module.json Vip =="
docker exec $C sh -lc 'cat /app/Modules/Vip/feature.json; echo; cat /app/Modules/Vip/module.json; echo; cat /app/Modules/VipCenter/feature.json 2>/dev/null; echo; cat /app/Modules/VipCenter/module.json 2>/dev/null'
echo "== rute Vip =="
docker exec $C sh -lc 'ls /app/Modules/Vip/Routes; grep -hE "Route::|prefix" /app/Modules/Vip/Routes/*.php | head -40'
echo "== tanda tangan Vip =="
docker exec $C sh -lc 'ls /app/Modules/Vip/signature.json 2>&1; ls /app/Modules/VipCenter/signature.json 2>&1'
echo "== ringkas f_vip__wares per level =="
docker exec $C php artisan tinker --execute='
foreach (\Illuminate\Support\Facades\DB::table("f_vip__wares")->select("level",\Illuminate\Support\Facades\DB::raw("count(*) c"))->groupBy("level")->orderBy("level")->get() as $r) echo "lv".$r->level."=".$r->c." ";
echo "\n";
foreach (\Illuminate\Support\Facades\DB::table("f_vip__wares")->where("level",7)->orderBy("sort")->get(["section","item","type","ware_id","title"]) as $w) echo $w->section."/".$w->item." t".$w->type." ware=".$w->ware_id." ".$w->title."\n";
' 2>&1 | tail -20
