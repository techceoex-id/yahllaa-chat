#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan tinker --execute='
$vis=\Modules\Ranking\Services\RankingVisibility::forViewer(1);
app()->instance(\Modules\Ranking\Services\RankingVisibility::class, $vis);
app()->instance(\Modules\Ranking\Ports\ScoreVisibility::class, $vis);
$u=\App\Models\User::find(1);
foreach ([[1,1],[2,1],[3,1]] as [$c,$t]) {
  try {
    $arr=json_decode(json_encode(app(\Modules\Ranking\Services\RankingService::class)->getRanking22($c,$t,$u,10)),true);
    $rows=array_merge($arr["top"] ?? [], $arr["other"] ?? []);
    $me=null;
    foreach ($rows as $r) if ((int)($r["user_id"] ?? 0)===1) { $me=$r; break; }
    echo "Y_c$c t$t jumlah=".count($rows)." uid1=".json_encode($me ? array_intersect_key($me, array_flip(["name","avatar","color_name","hidden","frame"])) : null)."\n";
  } catch (\Throwable $e) { echo "Y_ERR c$c ".substr($e->getMessage(),0,120)."\n"; }
}
' 2>&1 | grep -E "^Y_" | cut -c1-300
echo "DIAG_SELESAI"
