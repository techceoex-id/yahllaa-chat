#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== kolom f_vip__wares =="
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
echo implode(",", DB::getSchemaBuilder()->getColumnListing("f_vip__wares"))."\n";
foreach (DB::table("f_vip__wares")->where("level",7)->get() as $r) { echo json_encode($r)."\n"; }
' 2>&1 | tail -14
echo "== isi background level dari profile_card =="
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
$n=0;
foreach (DB::table("f_vip__levels")->orderBy("number")->get() as $lv) {
  $card = DB::table("f_vip__wares")->where("level",(int)$lv->number)->where("privilege","profile_card")->first();
  if (!$card) { echo "lv".$lv->number." tanpa profile_card\n"; continue; }
  $media = $card->media_url ?? $card->media ?? $card->image ?? null;
  if (!$media) { echo "lv".$lv->number." media kosong\n"; continue; }
  DB::table("f_vip__levels")->where("id",$lv->id)->update(["background"=>$media]);
  echo "lv".$lv->number." card=".$media."\n"; $n++;
}
echo "diisi=".$n."\n";
echo "== status pakai user 4 ==\n";
foreach (DB::table("f_vip__bag")->where("user_id",4)->get() as $b) echo "level=".$b->level." worn=".$b->is_worn." expires=".$b->expires_at."\n";
' 2>&1 | tail -20
echo "== cek ulang jawaban app =="
docker exec $C php artisan tinker --execute='
$u=\App\Models\User::query()->find(4); auth()->login($u);
$j=json_decode(app(\Modules\Vip\Http\Controllers\Api\VipController::class)->index(request())->getContent(), true);
foreach (($j["data"]["levels"] ?? []) as $lv) echo "lv".$lv["level"]." badge=".($lv["badge"]?"ada":"KOSONG")." card=".($lv["card"]?"ada":"KOSONG")." id=".count($lv["identity"]??[])." aset=".count($lv["assets"]??[])."\n";
' 2>&1 | tail -10
docker exec $C php artisan cache:clear >/dev/null 2>&1; docker exec $C php artisan octane:reload >/dev/null 2>&1; echo reload-ok
