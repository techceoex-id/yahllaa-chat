#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan tinker --execute='
foreach (\DB::table("f_vip__wares")->where("item","name")->orderBy("level")->get(["id","level","value"]) as $r) echo "A_row id=".$r->id." level=".$r->level." value=".json_encode($r->value)."\n";
$u=\App\Models\User::find(1);
\Modules\Vip\Services\VipService::forget(1);
$vip=\Modules\Vip\Services\VipService::active(1);
echo "B_aktif_level=".(int)$vip["level"]."\n";
echo "C_warna=".json_encode(\Modules\Vip\Services\VipService::privilegeColor($u))."\n";
echo "D_ncolor=".json_encode(\App\Support\IdentityAttributes::snapshot(1)["ncolor"] ?? null)."\n";
' 2>&1 | grep -E "^[A-D]_" | cut -c1-200
echo "DIAG_SELESAI"
