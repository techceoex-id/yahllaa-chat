#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== kategory tiap gift =="
docker exec -w /app $C php artisan tinker --execute='foreach (DB::table("gifts")->orderBy("id")->get() as $r) { $a=(array)$r; echo $a["id"],"|",$a["name"],"|cat=",($a["gift_category_id"]??"null"),"|type=",($a["type"]??"?"),"|e=",($a["enable"]??"-"),"|sort=",($a["sort"]??"-"),PHP_EOL; }' 2>&1 | tail -12
echo "== query langsung cat=2 =="
docker exec -w /app $C php artisan tinker --execute='$ids=app(\Modules\Gifts\Repositories\GiftRepository::class)->getByCategory(2,2)->pluck("id")->all(); echo "cat2: ",implode(",",$ids),PHP_EOL; $ids=app(\Modules\Gifts\Repositories\GiftRepository::class)->getByCategory(1,1)->pluck("id")->all(); echo "cat1: ",implode(",",$ids),PHP_EOL;' 2>&1 | tail -4
echo "== cache clear =="
docker exec -w /app $C php artisan cache:clear 2>&1 | tail -2
docker exec -w /app $C php artisan octane:reload 2>&1 | tail -2
