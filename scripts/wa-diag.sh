#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
docker exec $C php artisan tinker --execute='
$u = App\Models\User::query()->find(1);
$p = Modules\Vip\Services\VipService::page($u);
$bad = [];
foreach ($p["levels"] as $i => $lv) {
  foreach (["level","price","days"] as $k) { if (!is_int($lv[$k] ?? null)) $bad[] = "level[$i].$k=".var_export($lv[$k] ?? null, true); }
  foreach (($lv["privileges"] ?? []) as $j => $pr) { if (!is_int($pr["kind"] ?? null)) $bad[] = "level[$i].privileges[$j].kind=".var_export($pr["kind"] ?? null, true); }
}
if (!is_int($p["active_level"] ?? null)) $bad[] = "active_level=".var_export($p["active_level"] ?? null, true);
echo "levels=".count($p["levels"])." nulls=".count($bad)."\n";
echo implode("\n", array_slice($bad, 0, 12))."\n";
' 2>&1 | tail -16
