#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan tinker --execute='
for ($lv=1; $lv<=7; $lv++) {
  $has = \DB::table("f_vip__privileges")->where("level",$lv)->where("kind",30)->exists();
  if (!$has) {
    \DB::table("f_vip__privileges")->insert([
      "level"=>$lv,"kind"=>30,"name"=>"Hide ranking","mode"=>"switch","user_switch"=>1,
      "created_at"=>now(),"updated_at"=>now(),
    ]);
  }
}
foreach (\DB::table("f_vip__privileges")->where("kind",30)->orderBy("level")->get(["level","kind","name","mode","user_switch"]) as $r)
  echo "A_row L".$r->level." kind=".$r->kind." ".$r->name." mode=".$r->mode." sw=".$r->user_switch."\n";
echo "B_nama_mask=".\Modules\Vip\Services\VipService::HIDE_RANKING_NAME."\n";
echo "C_warna_mask=".\Modules\Vip\Services\VipService::HIDE_RANKING_COLOR."\n";
echo "D_avatar_mask=".json_encode(\Modules\Vip\Services\VipService::hideRankingAvatar())."\n";
echo "E_hides_user1=".json_encode(\Modules\Vip\Services\VipService::hidesRanking(\App\Models\User::find(1)))."\n";
' 2>&1 | grep -E "^[A-E]_" | cut -c1-200
echo "DIAG_SELESAI"
