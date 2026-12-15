#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
use Modules\VipCenter\Entities\VipLevel;
use Modules\VipCenter\Entities\VipWare;
// jenis privilege => tipe ware di Store
$map = ["avatar_frame"=>4, "chat_bubble"=>5, "entrance"=>6, "profile_frame"=>28];
$levels = VipLevel::query()->orderBy("number")->get();
$made = 0;
foreach ($levels as $lv) {
    foreach ($map as $kind => $type) {
        $ware = DB::table("wares")->where("type",$type)->where("enable",1)
            ->whereRaw("REPLACE(LOWER(name),\" \",\"\") = ?", ["vip".$lv->number])
            ->orderBy("id")->first();
        if (!$ware) { echo "lv".$lv->number." ".$kind.": TIDAK ADA ware\n"; continue; }
        VipWare::query()->updateOrCreate(["level_id"=>$lv->id,"privilege"=>$kind], ["ware_id"=>$ware->id]);
        $made++;
        echo "lv".$lv->number." ".$kind." -> ware ".$ware->id." (".$ware->name.")\n";
    }
}
echo "TERSAMBUNG=".$made." total_baris=".VipWare::query()->count()."\n";
// semua level harus membawa privilege untuk ware yang ada (tanpa menghapus yang sudah ada)
foreach ($levels as $lv) {
    $have = (array) $lv->privilegeList();
    $need = array_values(array_unique(array_merge($have, array_keys($map))));
    if ($need !== $have) { $lv->privileges = json_encode($need); $lv->save(); echo "lv".$lv->number." privileges: ".count($have)."->".count($need)."\n"; }
}
' 2>&1 | tail -45
echo "== uji data yang dibaca app =="
docker exec $C php artisan tinker --execute='
$m = \Modules\VipCenter\Support\VipWares::mapForLevels();
foreach ($m as $id=>$row) echo "level_id ".$id.": ".implode(",", array_keys($row))."\n";
' 2>&1 | tail -10
docker exec $C php artisan cache:clear 2>&1 | tail -1
docker exec $C php artisan octane:reload 2>&1 | tail -1
