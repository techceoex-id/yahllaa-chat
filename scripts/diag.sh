#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
docker exec "$C" php artisan tinker --execute='
$ts = \DB::select("SHOW TABLES");
$names = array_map(fn($r)=>array_values((array)$r)[0], $ts);
foreach (["package","gift","channel","topup","qris","dana"] as $k) {
  $hit = array_values(array_filter($names, fn($n)=>stripos($n,$k)!==false));
  echo "A_$k: ".implode(",", array_slice($hit,0,6))."\n";
}
$lv = \DB::table("f_vip__levels")->orderBy("level")->get(["level","name","price_coins","days","is_open","can_buy"]);
foreach ($lv as $r) echo "B_vip: L{$r->level} {$r->name} coins={$r->price_coins} hari={$r->days} buka={$r->is_open}\n";
$pv = \DB::table("f_vip__privileges")->where("level",7)->pluck("name")->all();
echo "C_priv7: ".implode(" | ", $pv)."\n";
' 2>&1 | grep -E "^[ABC]_" | cut -c1-300
echo "DIAG_SELESAI"
