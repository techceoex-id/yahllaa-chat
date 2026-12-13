#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "A_kolom_bag=$(docker exec "$C" php artisan tinker --execute='echo implode(",", \Illuminate\Support\Facades\Schema::getColumnListing("f_vip__bag"));' 2>&1 | tail -1)"
docker exec "$C" sh -c 'grep -E "^\[20" /app/storage/logs/laravel.log | tail -400 | grep -iE "f_vip__bag|VipBagItem|vip-dedicate|VipDedicate|SQLSTATE" | tail -4' | cut -c1-420 | sed 's/^/B_log: /'
docker exec "$C" php artisan tinker --execute='
try {
  $r = \Modules\Vip\Models\VipBagItem::create(["user_id"=>1,"level"=>7,"source"=>"admin","expires_at"=>now()->addDays(1),"activated_at"=>now(),"is_worn"=>0]);
  echo "C_buat: ok id=".$r->id."\n"; $r->delete();
} catch (\Throwable $e) { echo "C_buat: GAGAL ".substr($e->getMessage(),0,300)."\n"; }
' 2>&1 | grep -E "^C_" | cut -c1-400
echo "DIAG_SELESAI"
