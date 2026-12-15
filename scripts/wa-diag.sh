#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== backups =="
docker exec $C sh -lc 'ls -laht /app/storage/app/backups 2>/dev/null | head -15'
echo "== db host =="
docker exec $C sh -lc 'grep -E "^DB_(HOST|DATABASE|USERNAME|CONNECTION)=" /app/.env'
echo "== vip_levels sekarang =="
docker exec $C php artisan tinker --execute='
foreach (\Modules\VipCenter\Entities\VipLevel::query()->orderBy("number")->get() as $l) echo $l->id." n=".$l->number." ".$l->name." price=".$l->price." img=".($l->image?"ya":"-")." bg=".($l->background?"ya":"-")." upd=".$l->updated_at."\n";
echo "user_vips=".\Modules\VipCenter\Entities\UserVip::query()->count()."\n";
' 2>&1 | tail -12
echo "== binlog / dump lain =="
docker exec $C sh -lc 'find / -xdev \( -name "*.sql" -o -name "*.sql.gz" -o -name "*dump*" \) -mtime -10 -size +10k 2>/dev/null | grep -v vendor | head -10'
