#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== error log terakhir =="
docker exec $C sh -lc "grep -h -B0 -A3 'SpecialId\|special_id\|special-id' /app/storage/logs/laravel*.log 2>/dev/null | grep -i 'ERROR\|Exception\|SQLSTATE' | tail -6 | cut -c1-260"
echo "== dedicate controller =="
docker exec $C sh -lc "grep -n 'function\|validate\|required\|exists\|Rule' /app/Modules/SpecialId/Http/Controllers/Admin/DedicateController.php | head -30"
echo "== tabel owners kolom =="
docker exec -w /app $C php artisan tinker --execute='foreach(["special_id_owners","special_id_wares","special_id_plates"] as $t){ $c=DB::select("SELECT COLUMN_NAME n FROM information_schema.columns WHERE table_schema=DATABASE() AND table_name=?",[$t]); echo $t,": ",implode(",",array_map(fn($x)=>$x->n,$c)),PHP_EOL; }' 2>&1 | tail -4
echo "== ware dan plate =="
docker exec -w /app $C php artisan tinker --execute='foreach(DB::table("special_id_wares")->get() as $r){ echo json_encode($r),PHP_EOL; } foreach(DB::table("special_id_plates")->get() as $r){ echo "PLATE ",json_encode($r),PHP_EOL; }' 2>&1 | tail -8 | cut -c1-420
echo "== resource api =="
docker exec $C sh -lc "grep -n 'plate\|svga' /app/Modules/SpecialId/Http/Controllers/Api/V1/SpecialIdController.php /app/Modules/SpecialId/Services/SpecialIds.php | head -20"
