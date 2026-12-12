#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan tinker --execute='
use App\Services\SettingsService;
echo "A_sebelum=".json_encode(SettingsService::getSettingValue("identity_attributes_send"))."\n";
\DB::table("settings")->updateOrInsert(["key"=>"identity_attributes_send"],["value"=>"1","updated_at"=>now(),"created_at"=>now()]);
\Illuminate\Support\Facades\Cache::flush();
echo "B_sesudah=".json_encode(SettingsService::getSettingValue("identity_attributes_send"))."\n";
echo "C_sendEnabled=".json_encode(\App\Support\IdentityAttributes::sendEnabled())."\n";
\Modules\Vip\Services\VipService::forget(1);
echo "D_snapshot=".json_encode(\App\Support\IdentityAttributes::snapshot(1))."\n";
echo "E_forToken=".json_encode(\App\Support\IdentityAttributes::forToken(1))."\n";
' 2>&1 | grep -E "^[A-E]_" | cut -c1-300
echo "DIAG_SELESAI"
