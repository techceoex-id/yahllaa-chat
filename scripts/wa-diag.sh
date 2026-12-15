#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== isi special_id_wares =="
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
echo "kolom: ".implode(",", DB::getSchemaBuilder()->getColumnListing("special_id_wares"))."\n";
foreach (DB::table("special_id_wares")->get() as $r) echo json_encode($r, JSON_UNESCAPED_SLASHES)."\n";
echo "-- categories --\n";
foreach (DB::table("special_id_categories")->get() as $r) echo json_encode($r, JSON_UNESCAPED_SLASHES)."\n";
' 2>&1 | tail -14
echo "== struktur modul =="
docker exec $C sh -lc 'find /app/Modules/SpecialId -name "*.php" | grep -Ei "controller|route|service" | head -12'
echo "== rute v2 special-ids =="
docker exec $C php artisan route:list 2>&1 | grep -i "special" | head -8
