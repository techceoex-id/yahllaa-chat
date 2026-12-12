#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan tinker --execute='
\Modules\Vip\Services\VipService::forget(1);
$u=\App\Models\User::find(1);
echo "A_snapshot=".json_encode(\App\Support\IdentityAttributes::snapshot(1))."\n";
echo "B_forToken=".json_encode(\App\Support\IdentityAttributes::forToken(1))."\n";
echo "C_pushPayload=".json_encode(\App\Support\IdentityAttributes::pushPayload(1))."\n";
echo "D_sendEnabled=".json_encode(\App\Support\IdentityAttributes::sendEnabled())."\n";
echo "E_sinks=".implode(",", array_keys(\App\Support\IdentityAttributes::sinks()))."\n";
echo "F_extras=".json_encode($u->extras ?? null)."\n";
' 2>&1 | grep -E "^[A-F]_" | cut -c1-400
echo "DIAG_SELESAI"
