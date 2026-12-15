#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
docker exec $C php artisan tinker --execute='
$u = App\Models\User::query()->find(1);
try {
  $c = app(Modules\SpecialId\Http\Controllers\Api\V1\SpecialIdController::class);
  $r = Illuminate\Http\Request::create("/api/v2/special-ids", "GET");
  $r->setUserResolver(fn () => $u);
  $res = $c->index($r);
  echo "HASIL_OK len=".strlen($res->getContent())." isi=".substr($res->getContent(),0,200)."\n";
} catch (\Throwable $e) {
  echo "HASIL_ERR ".get_class($e).": ".$e->getMessage()." @ ".basename($e->getFile()).":".$e->getLine()."\n";
}
' 2>&1 | grep HASIL_
echo "== log error =="
docker exec $C sh -c 'grep -a "special-ids" storage/logs/laravel-2026-12-15.log | tail -2 | cut -c1-500'
docker exec $C sh -c 'grep -a -E "^\[2026-12-15" storage/logs/laravel-2026-12-15.log | grep -aiE "error|exception" | tail -4 | cut -c1-600'
