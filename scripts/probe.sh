#!/bin/sh
php artisan tinker --execute='
$n=0;
foreach (\Modules\Vip\Models\VipBagItem::query()->get() as $row) {
  $defs = \Modules\Vip\Models\VipPrivilege::where("level", $row->level)->where("mode","switch")->pluck("kind");
  $sw = [];
  foreach ($defs as $k) { $sw[(string)$k] = true; }
  $row->switches = $sw; $row->save(); $n++;
  \Modules\Vip\Services\VipService::forget((int)$row->user_id);
}
echo "DISET=".$n."\n";
foreach (\Modules\Vip\Models\VipBagItem::query()->orderByDesc("id")->limit(5)->get() as $r) { $sw = is_array($r->switches)?$r->switches:(json_decode((string)$r->switches,true)?:[]); echo "BARIS=uid".$r->user_id." lv".$r->level." hidup=".count(array_filter($sw))."/".count($sw)."\n"; }
' 2>&1 | grep -E "^DISET=|^BARIS=" | cut -c1-160
