#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== vip_wares =="
docker exec $C php artisan tinker --execute='
echo "baris=".\Modules\VipCenter\Entities\VipWare::query()->count()."\n";
foreach (\Modules\VipCenter\Entities\VipWare::query()->orderBy("level_id")->get() as $r) echo "lv".$r->level_id." ".$r->privilege." -> ".$r->ware_id."\n";
' 2>&1 | tail -30
echo "== modul =="
docker exec $C php artisan module:list 2>&1 | grep "\[Disabled\]" || echo "semua Enabled"
