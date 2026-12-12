#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan tinker --execute='
echo "SEBELUM: ".\Modules\Vip\Services\VipService::active(1)["level"]."\n";
// VIP 7 yang dibeli belum dipakai (is_worn 0), jadi yang aktif masih VIP 1. Pakai VIP 7 dan nyalakan saklarnya.
\DB::table("f_vip__bag")->where("user_id",1)->update(["is_worn"=>0]);
\DB::table("f_vip__bag")->where("user_id",1)->where("level",7)->update([
  "is_worn"=>1, "activated_at"=>now(),
  "switches"=>json_encode(["13"=>true,"16"=>true,"17"=>true,"18"=>true,"19"=>true,"20"=>true,"29"=>true]),
  "updated_at"=>now(),
]);
\Modules\Vip\Services\VipService::forget(1);
$v=\Modules\Vip\Services\VipService::active(1);
echo "SESUDAH: level ".(int)$v["level"]."\n";
echo "WARNA NAMA: ".json_encode(\Modules\Vip\Services\VipService::privilegeColor(1))."\n";
echo "BADGE DIPAKAI:\n";
foreach (\DB::table("badge_users as bu")->join("badges as b","b.id","=","bu.badge_id")
  ->where("bu.user_id",1)->orderBy("bu.position")->get(["bu.id","b.name","b.vip","bu.shown","bu.position","bu.expires_at"]) as $r) {
  echo "  ".json_encode($r)."\n";
}
' 2>&1 | grep -vE "^\s*$|WARNING|Array to string" | tail -20
echo "DIAG_SELESAI"
