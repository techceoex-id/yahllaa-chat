#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
echo "A_syntax:"; docker exec "$C" sh -c 'cd /app && php -l Modules/Ranking/Services/RankingService.php; php -l Modules/Ranking/Providers/RankingServiceProvider.php'
echo "B_bak:"; docker exec "$C" sh -c 'ls -la /app/Modules/Ranking/Services/ | head'
echo "C_statuses:"; docker exec "$C" sh -c 'cat /app/storage/app/modules_statuses.json'
echo "D_module_json:"; docker exec "$C" sh -c 'cat /app/Modules/Ranking/module.json 2>/dev/null | head -20; ls /app/Modules/Ranking'
echo "E_boot_error:"; docker exec "$C" php artisan tinker --execute='
try { $p=new \Modules\Ranking\Providers\RankingServiceProvider(app()); echo "provider class ok\n"; } catch (\Throwable $e) { echo "ERR ".get_class($e).": ".substr($e->getMessage(),0,200)."\n"; }
' 2>&1 | tail -3
echo "F_log_ranking:"; docker exec "$C" sh -c 'grep -hiE "ranking" /app/storage/logs/laravel-*.log 2>/dev/null | grep -v "ranking:backfill" | tail -5 | cut -c1-300'
echo "DIAG_SELESAI"
