#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1; D=/app
echo "== baris pool =="
docker exec -w $D $C php artisan tinker --execute="foreach(\Modules\LuckyCashback\Entities\LuckyCashbackPool::query()->get() as \$p){ echo 'id='.\$p->id.' balance='.\$p->balance.PHP_EOL; }" 2>&1 | tail -4
echo "== isi ulang pool =="
docker exec -w $D $C php artisan tinker --execute="\Modules\LuckyCashback\Entities\LuckyCashbackPool::query()->update(['balance'=>1000000000]); echo 'balance='.\Modules\LuckyCashback\Entities\LuckyCashbackPool::query()->value('balance');" 2>&1 | tail -3
