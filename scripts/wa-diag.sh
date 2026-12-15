#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
docker exec $C php artisan tinker --execute='
$u = App\Models\User::query()->find(1);
auth()->login($u);
try {
  $c = app(Modules\SpecialId\Http\Controllers\Api\SpecialIdController::class);
  $r = Illuminate\Http\Request::create("/api/v2/special-ids", "GET");
  $r->setUserResolver(fn () => $u);
  $res = $c->index($r);
  echo "OK: ".substr($res->getContent(), 0, 200)."\n";
} catch (\Throwable $e) {
  echo "ERR: ".get_class($e).": ".$e->getMessage()."\n";
  echo "AT: ".$e->getFile().":".$e->getLine()."\n";
  echo "TRACE:\n".implode("\n", array_slice(explode("\n", $e->getTraceAsString()), 0, 6))."\n";
}
' 2>&1 | tail -14
