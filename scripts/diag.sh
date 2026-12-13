#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan tinker --execute='
$u=\App\Models\User::find(1);
auth()->setUser($u);
$req=\Illuminate\Http\Request::create("/api/ranking","POST",["class"=>1,"type"=>1]);
$req->setUserResolver(fn()=>$u);
$mw=new \Modules\Vip\Http\Middleware\HideRankingRows();
foreach ([1,2,3] as $cl) {
  $req=\Illuminate\Http\Request::create("/api/ranking","POST",["class"=>$cl,"type"=>1]);
  $req->setUserResolver(fn()=>$u);
  try {
    $resp=$mw->handle($req, function($r) use ($u,$cl){
      $vis=\Modules\Ranking\Services\RankingVisibility::forViewer($u);
      app()->instance(\Modules\Ranking\Services\RankingVisibility::class,$vis);
      app()->instance(\Modules\Ranking\Ports\ScoreVisibility::class,$vis);
      $data=app(\Modules\Ranking\Services\RankingService::class)->getRanking22($cl,1,$u,10);
      return response()->json(["data"=>$data]);
    });
    $arr=json_decode($resp->getContent(),true);
    $rows=array_merge($arr["data"]["top"] ?? [], $arr["data"]["other"] ?? []);
    foreach ($rows as $r) if ((int)($r["user_id"] ?? 0)===1) { echo "M_c$cl ".json_encode(array_intersect_key($r,array_flip(["name","avatar","color_name","hidden","frame"])))."\n"; break; }
  } catch (\Throwable $e) { echo "M_ERR c$cl ".substr($e->getMessage(),0,160)."\n"; }
}
' 2>&1 | grep -E "^M_" | cut -c1-300
echo "DIAG_SELESAI"
