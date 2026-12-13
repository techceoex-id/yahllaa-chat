#!/bin/sh
php artisan tinker --execute='
foreach ([1, 21] as $id) {
  $u = App\Models\User::find($id);
  $vip = \Modules\Vip\Services\VipService::active($u);
  $sw = $vip["switches"] ?? [];
  if (is_string($sw)) $sw = json_decode($sw, true) ?: [];
  echo "USER=".$id." level=".($vip["level"] ?? "TIDAK VIP")." switches=".json_encode($sw)."\n";
  $def = \Modules\Vip\Services\VipService::privilegeDef((int)($vip["level"] ?? 0), 9);
  echo "  DEF9=".json_encode($def)."\n";
  echo "  HAS9=".var_export(\Modules\Vip\Services\VipService::privilegeHas($u, 9), true)."\n";
  echo "  CALL9=".var_export(\App\Support\FeatureCalls::call("vip.privilege_has", false, $id, 9), true)."\n";
}
echo "DEFS9=".json_encode(\Modules\Vip\Models\VipPrivilege::where("kind",9)->get(["level","kind","mode","user_switch"])->toArray())."\n";
' 2>&1 | grep -E "^USER=|^  DEF9=|^  HAS9=|^  CALL9=|^DEFS9=" | cut -c1-400
