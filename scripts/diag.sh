#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
echo "A_log_terakhir:"
docker exec "$C" sh -c 'tail -n 400 /app/storage/logs/laravel-*.log 2>/dev/null | grep -E "ERROR|Exception|Ranking" | tail -6 | cut -c1-420'
docker exec "$C" php artisan tinker --execute='
$vis=\Modules\Ranking\Services\RankingVisibility::forViewer(1);
app()->instance(\Modules\Ranking\Services\RankingVisibility::class, $vis);
app()->instance(\Modules\Ranking\Ports\ScoreVisibility::class, $vis);
$u=\App\Models\User::find(1);
foreach ([[1,1],[1,2],[1,3],[2,1],[3,1]] as [$c,$t]) {
  try { $r=app(\Modules\Ranking\Services\RankingService::class)->getRanking22($c,$t,$u,10); echo "Z_c$c t$t OK\n"; }
  catch (\Throwable $e) { echo "Z_c$c t$t ERR ".get_class($e).": ".substr($e->getMessage(),0,200)." @ ".basename($e->getFile()).":".$e->getLine()."\n"; }
}
' 2>&1 | grep -E "^Z_" | cut -c1-320
echo "DIAG_SELESAI"
