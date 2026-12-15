#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== default di kode =="
docker exec $C sh -lc 'grep -n "BANNER_MIN\|banner_min" /app/Modules/LuckyCashback/Support/LuckyCashbackSettings.php | head -12'
echo "== nilai yang dipakai service =="
docker exec $C php artisan tinker --execute='
$r = new ReflectionClass(\Modules\LuckyCashback\Support\LuckyCashbackSettings::class);
$o = $r->newInstanceWithoutConstructor();
$m = $r->getMethod("all"); $m->setAccessible(true);
$all = $m->invoke($o);
foreach ($all as $k=>$v) if (stripos($k,"banner")!==false) echo $k." = ".json_encode($v)."\n";
' 2>&1 | tail -8
echo "== simulasi round mult 3 =="
docker exec $C php artisan tinker --execute='
use Modules\LuckyCashback\Entities\LuckyCashbackRound as R;
$round = new R(["cost"=>10000,"number"=>1,"multiplier"=>3,"win"=>30000,"base_win"=>500,"user_id"=>4,"room_id"=>1]);
echo "totalWin=".$round->totalWin()."\n";
$svc = app(\Modules\LuckyCashback\Services\LuckyCashbackRoundService::class);
$ref = new ReflectionClass($svc);
$m = $ref->getMethod("payload"); $m->setAccessible(true);
$p = $m->invoke($svc, $round);
echo "banner=".json_encode($p["banner"] ?? null)." mult=".json_encode($p["mult"] ?? null)."\n";
' 2>&1 | tail -8
