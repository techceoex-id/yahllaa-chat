#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== setting sekarang =="
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
foreach (DB::table("settings")->where("key","like","lucky_cashback%")->orderBy("key")->get(["key","value"]) as $s) echo $s->key." = ".substr((string)$s->value,0,80)."\n";
' 2>&1 | tail -20
echo "== set banner_min_multiplier = 3 =="
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
$k="lucky_cashback_banner_min_multiplier";
$now = DB::table("settings")->where("key",$k)->first();
if ($now) { DB::table("settings")->where("key",$k)->update(["value"=>"3","updated_at"=>now()]); echo "diubah dari ".$now->value." ke 3\n"; }
else { DB::table("settings")->insert(["key"=>$k,"value"=>"3","created_at"=>now(),"updated_at"=>now()]); echo "dibuat = 3\n"; }
$k2="lucky_cashback_banner_min_win";
$w = DB::table("settings")->where("key",$k2)->first();
echo "min_win sekarang: ".($w->value ?? "tidak ada")."\n";
' 2>&1 | tail -6
echo "== cek hasil =="
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
foreach (DB::table("settings")->whereIn("key",["lucky_cashback_banner_min_multiplier","lucky_cashback_banner_min_win"])->get(["key","value"]) as $s) echo $s->key." = ".$s->value."\n";
' 2>&1 | tail -5
docker exec $C php artisan cache:clear >/dev/null 2>&1
docker exec $C php artisan octane:reload >/dev/null 2>&1
echo reload-ok
docker exec $C php artisan module:list 2>&1 | grep -c "\[Enabled\]"
