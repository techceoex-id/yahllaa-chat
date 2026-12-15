#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== modul =="
docker exec $C php artisan module:list 2>&1 | grep -E "Vip"
echo "== panel vip hidup? =="
for p in admin/vip-wares admin/vip-levels admin/vip-privileges admin/vip-settings; do
  docker exec $C sh -c "curl -s -o /dev/null -w '$p %{http_code}\n' http://127.0.0.1:8000/$p"
done
echo "== baris f_vip__wares per level =="
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
foreach (DB::table("f_vip__wares")->select("level",DB::raw("count(*) c"))->groupBy("level")->orderBy("level")->get() as $r) echo "lv".$r->level."=".$r->c." ";
echo "\n== VIP 7 ==";
foreach (DB::table("f_vip__wares")->where("level",7)->orderBy("sort")->get() as $w) echo $w->section."/".$w->item." ware=".($w->ware_id ?? "-")." media=".($w->media_url?"ada":"-")."\n";
' 2>&1 | tail -16
