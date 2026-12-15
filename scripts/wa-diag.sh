#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== hit endpoint special-ids di log nginx =="
docker exec $C sh -lc 'ls /var/log/nginx/ 2>/dev/null | head'
for f in access.log; do
  docker exec $C sh -c "grep -h 'special-ids' /var/log/nginx/$f 2>/dev/null | tail -12" || true
done
docker exec $C sh -c "grep -rh 'special-ids' /var/www/*/storage/logs/*.log 2>/dev/null | tail -5" || true
echo "== tabel store/mall types =="
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
foreach (DB::select("show tables") as $t) { $n=array_values((array)$t)[0];
  if (preg_match("/store|mall/i",$n)) {
    $cols=DB::getSchemaBuilder()->getColumnListing($n);
    echo $n." [".implode(",",array_slice($cols,0,8))."] rows=".DB::table($n)->count()."\n";
  } }
' 2>&1 | tail -20
