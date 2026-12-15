#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
$n=0;
foreach (DB::table("f_vip__levels")->orderBy("level")->get() as $lv) {
  if (trim((string) $lv->card_url) !== "") { echo "lv".$lv->level." sudah ada card\n"; continue; }
  $card = DB::table("f_vip__wares")->where("level",(int)$lv->level)->where("item","profile_card")->first();
  if (!$card || !$card->media_url) { echo "lv".$lv->level." tanpa profile_card\n"; continue; }
  DB::table("f_vip__levels")->where("id",$lv->id)->update(["card_url"=>$card->media_url]);
  echo "lv".$lv->level." card_url=".$card->media_url."\n"; $n++;
}
echo "diisi=".$n."\n";
' 2>&1 | tail -12
echo "== cek jawaban app =="
docker exec $C php artisan tinker --execute='
$u=\App\Models\User::query()->find(4); auth()->login($u);
$j=json_decode(app(\Modules\Vip\Http\Controllers\Api\VipController::class)->index(request())->getContent(), true);
foreach (($j["data"]["levels"] ?? []) as $lv) echo "lv".$lv["level"]." badge=".($lv["badge"]?"ada":"KOSONG")." card=".($lv["card"]?"ada":"KOSONG")." identity=".count($lv["identity"]??[])."\n";
' 2>&1 | tail -9
docker exec $C php artisan cache:clear >/dev/null 2>&1; docker exec $C php artisan octane:reload >/dev/null 2>&1; echo reload-ok
