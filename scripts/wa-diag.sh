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
  echo "OK len=".strlen($res->getContent())."\n";
  echo substr($res->getContent(), 0, 300)."\n";
} catch (\Throwable $e) {
  echo "ERR ".get_class($e).": ".$e->getMessage()."\n";
  echo "AT ".$e->getFile().":".$e->getLine()."\n";
}
' 2>&1 | tail -8
echo "== log ekor =="
docker exec $C sh -c 'ls -t storage/logs/*.log 2>/dev/null | head -3'
docker exec $C sh -c 'tail -n 60 storage/logs/laravel.log 2>/dev/null | grep -E "^\[" | tail -6'
