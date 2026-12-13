#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
echo "A_mysterious=$(docker exec "$C" sh -c 'grep -c "HIDE_RANKING_NAME" /app/Modules/Ranking/Services/RankingService.php')"
docker exec "$C" php artisan tinker --execute='
$u=\App\Models\User::find(1);
$arr=json_decode(json_encode(app(\Modules\Ranking\Services\RankingService::class)->getRanking22(1,1,$u,10)),true);
$rows=array_merge($arr["top"] ?? [], $arr["other"] ?? []);
foreach (array_slice($rows,0,2) as $r) echo "B_row ".json_encode(array_intersect_key($r, array_flip(["user_id","name","avatar","color_name","hidden"])))."\n";
' 2>&1 | grep -E "^B_row" | cut -c1-300
echo "DIAG_SELESAI"
