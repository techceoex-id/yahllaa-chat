#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
echo "== sisa adapter buatan saya? =="
docker exec $C sh -lc 'grep -c "VipV1Controller" /app/routes/api.php; ls /app/app/Http/Controllers/Api/VipV1Controller.php 2>&1'
echo "== jawaban asli modul Vip untuk user 4 (VIP 7 aktif) =="
docker exec $C php artisan tinker --execute='
$u = \App\Models\User::query()->find(4);
auth()->login($u);
$c = app(\Modules\Vip\Http\Controllers\Api\VipController::class);
$j = json_decode($c->index(request())->getContent(), true);
$d = $j["data"] ?? $j;
echo "active_level=".json_encode($d["active_level"] ?? null)." coin_image=".json_encode($d["coin_image"] ?? null)."\n";
foreach (($d["levels"] ?? []) as $lv) { if (($lv["level"] ?? 0) == 7) {
  echo "lv7 badge=".json_encode($lv["badge"] ?? null)." card=".json_encode($lv["card"] ?? null)."\n";
  foreach (["identity","assets"] as $sec) foreach (($lv[$sec] ?? []) as $it) echo $sec." ".$it["item"]." title=".$it["title"]." media=".json_encode($it["media"] ?? ($it["media_url"] ?? null))." value=".json_encode($it["value"] ?? null)."\n";
  echo "privileges=".count($lv["privileges"] ?? [])."\n";
}}
' 2>&1 | tail -30
echo "== url media bisa dibuka? =="
docker exec $C sh -lc 'curl -s -o /dev/null -w "badge %{http_code}\n" https://api.yahllaachat.my.id/storage/vip/badge_url_9MFe4h5T4v5z.webp; curl -s -o /dev/null -w "root %{http_code}\n" https://api.yahllaachat.my.id/'
