#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "A_file=$(docker exec "$C" sh -c 'grep -c "saveDedicated" /app/Modules/Vip/Admin/VipDedicateController.php')"
echo "B_toastr=$(docker exec "$C" sh -c 'grep -c "function admin_toastr" /app/vendor/encore/laravel-admin/src/helpers.php 2>/dev/null')"
docker exec "$C" php artisan tinker --execute='
request()->merge(["user_id"=>1,"level"=>7,"days"=>30,"is_worn"=>1]);
try {
  $c = new \Modules\Vip\Admin\VipDedicateController();
  $r = $c->store();
  echo "C_store: ok ".get_class($r)."\n";
} catch (\Throwable $e) {
  $m = $e->getMessage();
  echo "C_store: ".(str_contains($m,"Redirect")||str_contains($m,"redirect") ? "ok (redirect panel)" : "GAGAL ".substr($m,0,200))."\n";
}
$row = \Modules\Vip\Models\VipBagItem::where("user_id",1)->where("level",7)->first();
echo "D_baris: level=".$row->level." worn=".$row->is_worn." sampai=".$row->expires_at."\n";
echo "E_warna: [".(\Modules\Vip\Services\VipService::privilegeColor(\App\Models\User::find(1))??"")."]\n";
' 2>&1 | grep -E "^[CDE]_" | cut -c1-260
echo "DIAG_SELESAI"
