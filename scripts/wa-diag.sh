#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
echo "== special_id_wares ==\n";
foreach (DB::table("special_id_wares")->get() as $w) {
  echo "id=".$w->id." val=".$w->value." c1=".$w->color." c2=".$w->color2." c3=".$w->color3." c4=".$w->color4." efek=".$w->effect." capsule=".$w->capsule_color."/".$w->capsule_color2." tinggi=".($w->capsule_height??"-")." angka=".($w->number_size??"-")." kilau=".$w->shine_style."/".$w->shine_color."\n";
}
echo "== pemilik ==\n";
foreach (DB::table("special_id_owners")->orderByDesc("id")->limit(5)->get() as $o) echo json_encode($o)."\n";
' 2>&1 | tail -14
echo "== kolom baru ada? =="
docker exec $C php artisan tinker --execute='echo \Illuminate\Support\Facades\Schema::hasColumn("special_id_wares","capsule_height") ? "ya\n" : "belum\n";' 2>&1 | tail -2
