#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
echo "A_file_mysterious=$(docker exec "$C" sh -c 'grep -c "HIDE_RANKING_NAME" /app/Modules/Ranking/Services/RankingService.php')"
docker exec "$C" php artisan octane:reload >/dev/null 2>&1; sleep 4
docker exec "$C" php artisan tinker --execute='
$u=\App\Models\User::find(1);
$svc=app(\Modules\Ranking\Services\RankingService::class);
foreach ([[1,1],[1,3],[2,1],[3,1]] as [$class,$type]) {
  $arr=json_decode(json_encode($svc->getRanking22($class,$type,$u,10)),true);
  $rows=array_merge($arr["top"] ?? [], $arr["other"] ?? []);
  foreach (array_slice($rows,0,2) as $r) echo "B_c$class t$type ".json_encode(array_intersect_key($r, array_flip(["user_id","name","avatar","color_name","hidden","frame","vip_level"])))."\n";
}
' 2>&1 | grep -E "^B_" | cut -c1-330
echo "DIAG_SELESAI"
