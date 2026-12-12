#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan tinker --execute='
foreach ([1] as $uid) {
  $vip=\Modules\Vip\Services\VipService::active($uid);
  $w=\Modules\Vip\Models\VipWare::where("level",(int)$vip["level"])->where("item","title")->first();
  $img = $w && $w->media_url ? getImagePath($w->media_url) : "";
  $txt = trim((string)($w->value ?? ""));
  if ($img === "" && $txt === "") $txt = "VIP".(int)$vip["level"];
  echo "A_uid$uid level=".(int)$vip["level"]." title_text=".json_encode($txt)." image=".json_encode($img)."\n";
  echo "B_warna=".json_encode(\Modules\Vip\Services\VipService::privilegeColor(\App\Models\User::find($uid)))."\n";
}
' 2>&1 | grep -E "^[AB]_"
echo "DIAG_SELESAI"
