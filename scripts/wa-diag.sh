#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== tabel special id =="
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
foreach (DB::select("show tables") as $t) { $n=array_values((array)$t)[0]; if (preg_match("/special|uniq|id_/i",$n)) echo $n." rows=".DB::table($n)->count()."\n"; }
' 2>&1 | tail -12
echo "== isi wares =="
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
$t="f_special_id__wares";
if (!DB::getSchemaBuilder()->hasTable($t)) { echo "tabel $t tidak ada\n"; }
else {
 echo "kolom: ".implode(",", DB::getSchemaBuilder()->getColumnListing($t))."\n";
 foreach (DB::table($t)->limit(12)->get() as $r) echo substr(json_encode($r, JSON_UNESCAPED_SLASHES),0,300)."\n";
}
' 2>&1 | tail -16
echo "== endpoint untuk user 4 =="
docker exec $C php artisan tinker --execute='
$u=\App\Models\User::query()->find(4); auth()->login($u);
$c=app(\Modules\SpecialId\Http\Controllers\Api\SpecialIdController::class);
$j=json_decode($c->index(request())->getContent(), true);
$d=$j["data"] ?? [];
echo "categories=".count($d["categories"]??[])." wares=".count($d["wares"]??[])." mine=".count($d["mine"]??[])." worn=".json_encode($d["worn"]??null)."\n";
foreach (array_slice($d["wares"]??[],0,6) as $w) echo json_encode(["id"=>$w["id"]??null,"value"=>$w["value"]??null,"price"=>$w["price"]??null,"taken"=>$w["taken"]??null,"cat"=>$w["category"]??null])."\n";
' 2>&1 | tail -12
echo "== filter di controller =="
docker exec $C sh -lc 'grep -n "where\|is_sale\|for_sale\|active\|taken" /app/Modules/SpecialId/Http/Controllers/Api/SpecialIdController.php | head -20'
