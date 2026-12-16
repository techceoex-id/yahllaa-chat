#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
docker exec $C php artisan tinker --execute='
use Illuminate\Support\Facades\DB;
$d = app(App\Contracts\DisplayId::class);
echo "== baris pemilik ==\n";
foreach (DB::table("special_id_owners")->get() as $r) { echo "user=".$r->user_id." ware=".$r->ware_id." worn=".$r->worn." exp=".$r->expires_at."\n"; }
echo "resolve(100001) sekarang: "; var_export($d->resolveSearch("100001")); echo "\n";
echo "== uji dalam transaksi (dipasang) ==\n";
DB::beginTransaction();
DB::table("special_id_owners")->where("ware_id", 3)->update(["worn" => 1, "expires_at" => now()->addDays(30)]);
echo "resolve(100001) dipasang: "; var_export($d->resolveSearch("100001")); echo "\n";
echo "contains: "; var_export($d->userIdsMatching("1000", "contains")); echo "\n";
DB::rollBack();
echo "== sesudah rollback ==\n";
echo "resolve(100001): "; var_export($d->resolveSearch("100001")); echo "\n";
' 2>&1 | grep -vE "warning|WARNING" | tail -14
