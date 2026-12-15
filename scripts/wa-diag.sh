#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== file gifts module =="
docker exec $C sh -lc "ls /app/Modules/Gifts/Http/Controllers/Api/"
echo "== method v2 =="
docker exec $C sh -lc "sed -n '1,120p' /app/Modules/Gifts/Http/Controllers/Api/GiftController.php | grep -n 'Cache\|type\|enable\|gift_category\|function\|where' | head -40"
echo "== kategori gift =="
docker exec -w /app $C php artisan tinker --execute='foreach (DB::table("gift_categories")->get() as $r) { $a=(array)$r; echo $a["id"],"|",($a["name"]??""),"|type=",($a["type"]??"-"),PHP_EOL; }' 2>&1 | tail -8
echo "== place gift row =="
docker exec -w /app $C php artisan tinker --execute='$a=(array)DB::table("gifts")->where("id",9)->first(); foreach($a as $k=>$v){ echo $k,"=",substr((string)$v,0,60),PHP_EOL; }' 2>&1 | tail -22
