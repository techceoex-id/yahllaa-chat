#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan tinker --execute='
// pindahkan warna yang tersimpan di baris Chat Color ke baris Name, supaya panel menampilkannya saat Name dibuka
$moved=0;
foreach (\DB::table("f_vip__wares")->where("item","chat_color")->get() as $cc) {
  $name = \DB::table("f_vip__wares")->where("level",$cc->level)->where("item","name")->first();
  if (!$name) continue;
  if (trim((string)($name->value ?? "")) === "" && str_starts_with((string)$cc->value, "#")) {
    \DB::table("f_vip__wares")->where("id",$name->id)->update(["value"=>$cc->value,"type"=>18,"updated_at"=>now()]);
    $moved++;
  }
}
echo "A_dipindah=$moved\n";
foreach (\DB::table("f_vip__wares")->whereIn("item",["name","title"])->orderBy("level")->get(["level","item","type","value"]) as $r) echo "B_".json_encode($r)."\n";
\Modules\Vip\Services\VipService::forget(1);
echo "C_warna_user1=".json_encode(\Modules\Vip\Services\VipService::privilegeColor(\App\Models\User::find(1)))."\n";
' 2>&1 | grep -E "^[A-C]_"
echo "DIAG_SELESAI"
