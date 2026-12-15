#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== vip_wares =="
docker exec $C php artisan tinker --execute='
echo "total=".\Modules\VipCenter\Entities\VipWare::query()->count()."\n";
echo "terisi=".\Modules\VipCenter\Entities\VipWare::query()->where("ware_id",">",0)->count()."\n";
foreach (\Modules\VipCenter\Entities\VipWare::query()->orderBy("id")->limit(12)->get() as $r) echo $r->id." lv=".$r->level_id." ".$r->privilege." ware=".$r->ware_id."\n";
echo "levels=".\Modules\VipCenter\Entities\VipLevel::query()->count()."\n";
' 2>&1 | tail -20
echo "== backup tabel? =="
docker exec $C sh -lc 'ls /app/storage/app 2>/dev/null | head; ls /tmp/*.bak /tmp/*.sql 2>/dev/null | head'
echo "== view vip wares =="
docker exec $C sh -lc 'ls /app/Modules/VipCenter/Resources/views/admin/'
docker exec $C sh -lc 'ls -la /app/Modules/VipCenter/Resources/views/admin/ /app/Modules/VipCenter/Http/Controllers/Web/ | head -30'
