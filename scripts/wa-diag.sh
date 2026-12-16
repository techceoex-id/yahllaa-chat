#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
docker exec $C php artisan tinker --execute='
$repo = app(App\Repositories\Community\SearchRepositoryInterface::class);
echo "repo: ".get_class($repo)."\n";
$r = $repo->userSearchHandV2(56, "100001", []);
echo "repo hasil 100001: ".count($r)."\n";
foreach ($r as $u) echo " - ".$u->id." ".$u->name."\n";
$r2 = $repo->userSearchHandV2(56, "111111", []);
echo "repo hasil 111111: ".count($r2)."\n";
echo "binding: ".get_class(app(App\Contracts\DisplayId::class))."\n";
' 2>&1 | grep -v -i warning | tail -8
echo "== route search/users =="
docker exec $C php artisan route:list --path=search/users 2>/dev/null | head -4
echo "== filter pencarian =="
docker exec $C php artisan tinker --execute='echo json_encode(App\Support\SearchFilters::excludedUserIds(56));' 2>&1 | tail -1
