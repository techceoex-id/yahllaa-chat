#!/bin/sh
echo "A_kode=$(grep -c "mapWithKeys(fn (\$k) => \[(string) \$k => true\])" Modules/Vip/Services/VipService.php 2>/dev/null)"
php artisan tinker --execute='
$n=0; $tot=0;
foreach (\Modules\Vip\Models\VipBagItem::query()->get() as $row) {
  $tot++;
  $defs = \Modules\Vip\Models\VipPrivilege::where("level", $row->level)->where("mode","switch")->pluck("kind");
  $sw = is_array($row->switches) ? $row->switches : (json_decode((string)$row->switches, true) ?: []);
  $ch=false;
  foreach ($defs as $k) { if (! array_key_exists((string)$k, $sw)) { $sw[(string)$k] = true; $ch=true; } }
  if ($ch) { $row->switches = $sw; $row->save(); $n++; }
  \Modules\Vip\Services\VipService::forget((int)$row->user_id);
}
echo "ISI_ULANG=".$n." dari ".$tot." baris\n";
foreach (\Modules\Vip\Models\VipBagItem::query()->orderByDesc("id")->limit(5)->get() as $r) { $sw = is_array($r->switches)?$r->switches:(json_decode((string)$r->switches,true)?:[]); echo "BARIS=uid".$r->user_id." lv".$r->level." hidup=".count(array_filter($sw))."/".count($sw)."\n"; }
' 2>&1 | grep -E "^ISI_ULANG=|^BARIS=" | cut -c1-160
