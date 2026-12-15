#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== kolom gifts =="
docker exec -w /app $C php artisan tinker --execute='$c=DB::select("SELECT COLUMN_NAME FROM information_schema.columns WHERE table_schema=DATABASE() AND table_name=\"gifts\""); echo implode(",", array_map(fn($x)=>$x->COLUMN_NAME,$c)), PHP_EOL;' 2>&1 | tail -3
echo "== gift terbaru =="
docker exec -w /app $C php artisan tinker --execute='foreach (DB::table("gifts")->orderByDesc("id")->limit(8)->get() as $r) { $a=(array)$r; echo $a["id"],"|",($a["name"]??""),"|",($a["price"]??""),"|t=",($a["type"]??"?"),"|s=",($a["status"]??"-"),"|e=",($a["enable"]??"-"),"|",($a["created_at"]??""),PHP_EOL; }' 2>&1 | tail -10
echo "== rute gifts v2 =="
docker exec -w /app $C php artisan route:list 2>/dev/null | grep -i "gifts/v2" | head -5
echo "== controller v2 =="
docker exec $C sh -lc "grep -rn 'type' /app/app/Http/Controllers/Api/GiftController.php 2>/dev/null | head -20"
