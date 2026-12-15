#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== kolom f_vip__levels =="
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
echo implode(",", DB::getSchemaBuilder()->getColumnListing("f_vip__levels"))."\n";
foreach (DB::table("f_vip__levels")->get() as $r) echo json_encode(["id"=>$r->id,"level"=>$r->level ?? null,"background"=>$r->background ?? null])."\n";
' 2>&1 | tail -10
echo "== isi background =="
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
$n=0;
foreach (DB::table("f_vip__levels")->orderBy("id")->get() as $lv) {
  $num = (int) ($lv->level ?? $lv->id);
  $card = DB::table("f_vip__wares")->where("level",$num)->where("item","profile_card")->first();
  if (!$card || !$card->media_url) { echo "lv".$num." tanpa profile_card\n"; continue; }
  DB::table("f_vip__levels")->where("id",$lv->id)->update(["background"=>$card->media_url]);
  echo "lv".$num." card=".$card->media_url."\n"; $n++;
}
echo "diisi=".$n."\n";
' 2>&1 | tail -12
echo "== cek jawaban app =="
docker exec $C php artisan tinker --execute='
$u=\App\Models\User::query()->find(4); auth()->login($u);
$j=json_decode(app(\Modules\Vip\Http\Controllers\Api\VipController::class)->index(request())->getContent(), true);
foreach (($j["data"]["levels"] ?? []) as $lv) echo "lv".$lv["level"]." badge=".($lv["badge"]?"ada":"KOSONG")." card=".($lv["card"]?"ada":"KOSONG")." id=".count($lv["identity"]??[])."\n";
' 2>&1 | tail -9
docker exec $C php artisan cache:clear >/dev/null 2>&1; docker exec $C php artisan octane:reload >/dev/null 2>&1; echo reload-ok
