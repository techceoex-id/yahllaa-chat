#!/usr/bin/env bash
set -u
C=$(docker ps --format '{{.Names}}' | grep -E 'appgo.*app' | grep -v caddy | grep -v jobs | head -1)
docker exec "$C" php artisan tinker --execute='
echo "KOLOM badges: ".implode(",", \Schema::getColumnListing("badges"))."\n";
foreach (\DB::table("badges")->get() as $b) { echo "BADGE ".json_encode($b)."\n"; }
echo "\nDIPAKAI USER 1:\n";
foreach (\DB::table("badge_users as bu")->join("badges as b","b.id","=","bu.badge_id")
  ->where("bu.user_id",1)->orderBy("bu.position")->get() as $r) {
  $a=(array)$r;
  echo "  badge_id=".$a["badge_id"]." name=".($a["name"] ?? "-")." shown=".$a["shown"]." pos=".$a["position"]." exp=".$a["expires_at"]."\n";
}
echo "\nVIP AKTIF: ".(int)\Modules\Vip\Services\VipService::active(1)["level"]."\n";
' 2>&1 | grep -vE "^\s*$|WARNING|Array to string|INFO" | tail -30
echo "DIAG_SELESAI"
