#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
echo "A_file_di_server:"; docker exec "$C" sh -c 'grep -c "Mysterious\|HIDE_RANKING_NAME" /app/Modules/Ranking/Services/RankingService.php; ls -la /app/Modules/Ranking/Services/RankingService.php' 2>&1 | head -3
docker exec "$C" php artisan tinker --execute='
echo "B_call_id1=".json_encode(\App\Support\FeatureCalls::call("vip.privilege_has", false, 1, 30))."\n";
echo "C_call_str=".json_encode(\App\Support\FeatureCalls::call("vip.privilege_has", false, "1", 30))."\n";
echo "D_has_feature=".json_encode(\App\Support\FeatureCalls::has("vip.privilege_has"))."\n";
$u=\App\Models\User::find(1);
echo "E_call_userobj=".json_encode(\App\Support\FeatureCalls::call("vip.privilege_has", false, $u, 30))."\n";
' 2>&1 | grep -E "^[B-E]_"
echo "DIAG_SELESAI"
