#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan tinker --execute='
$u=\App\Models\User::find(1);
try {
  $svc=app(\Modules\Ranking\Services\RankingService::class);
  $arr=json_decode(json_encode($svc->getRanking22(1,1,$u,10)),true);
  $rows=array_merge($arr["top"] ?? [], $arr["other"] ?? []);
  echo "X_jumlah=".count($rows)."\n";
  foreach (array_slice($rows,0,3) as $r) echo "X_row ".json_encode(array_intersect_key($r, array_flip(["user_id","name","avatar","color_name","hidden"])))."\n";
} catch (\Throwable $e) { echo "X_ERR ".get_class($e)." ".substr($e->getMessage(),0,180)."\n"; }
' 2>&1 | grep -E "^X_" | cut -c1-300
echo "DIAG_SELESAI"
