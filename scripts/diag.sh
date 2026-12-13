#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan tinker --execute='
$u=\App\Models\User::find(1);
$svc=app(\Modules\Ranking\Services\RankingService::class);
foreach ([[1,1],[1,2],[2,1],[3,1]] as [$class,$type]) {
  try {
    $data=$svc->getRanking22($class,$type,$u,10);
    $arr=json_decode(json_encode($data),true);
    $rows = $arr["top_users"] ?? $arr["data"] ?? $arr["users"] ?? $arr;
    echo "A_class=$class type=$type keys=".implode(",", array_keys($arr))."\n";
    $first = is_array($rows) ? ($rows[0] ?? null) : null;
    if (is_array($first)) echo "B_row0 ".json_encode(array_intersect_key($first, array_flip(["user_id","name","avatar","color_name","hidden","frame"])))."\n";
  } catch (\Throwable $e) { echo "A_ERR class=$class type=$type ".substr($e->getMessage(),0,120)."\n"; }
}
' 2>&1 | grep -E "^[AB]_" | cut -c1-300
echo "DIAG_SELESAI"
