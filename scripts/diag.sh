#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan tinker --execute='
$out=[];
foreach (["%badge%","%vip%"] as $like) { foreach (\DB::select("SHOW TABLES LIKE \"$like\"") as $r) { $out[]=array_values((array)$r)[0]; } }
echo "TABEL: ".implode(", ", array_unique($out))."\n\n";
foreach (array_unique($out) as $t) {
  $cols = \Schema::getColumnListing($t);
  if (!in_array("user_id", $cols)) continue;
  $rows = \DB::table($t)->where("user_id",1)->get();
  echo "== $t (".count($rows)." baris user 1) kolom: ".implode(",", $cols)."\n";
  foreach ($rows as $row) { echo json_encode($row)."\n"; }
  echo "\n";
}
echo "== VIP aktif: ".\Modules\Vip\Services\VipService::active(1) ? "ADA" : "TIDAK ADA";
echo "\n";
' 2>&1 | tail -40
echo "DIAG_SELESAI"
