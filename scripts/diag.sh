#!/usr/bin/env bash
set -u
echo "== containers =="; docker ps --format '{{.Names}}'
for C in $(docker ps --format '{{.Names}}'); do
  if docker exec "$C" sh -lc 'command -v php >/dev/null 2>&1' 2>/dev/null; then echo "php ada di $C"; echo "PHPCT=$C"; fi
done
PHPCT=$(for C in $(docker ps --format '{{.Names}}'); do docker exec "$C" sh -lc 'command -v php >/dev/null 2>&1' 2>/dev/null && echo "$C" && break; done)
echo "dipakai: $PHPCT"
[ -z "$PHPCT" ] && { echo "tidak ada container php"; 
echo "DIAG_SELESAI"; exit 0; }
docker exec "$PHPCT" sh -lc 'for d in /var/www/html /app /srv /var/www/*/; do [ -f "$d/artisan" ] && echo "ARTISAN=$d" && break; done'
D=$(docker exec "$PHPCT" sh -lc 'for d in /var/www/html /app /srv /var/www/*/; do [ -f "$d/artisan" ] && echo "$d" && break; done')
docker exec -w "$D" "$PHPCT" php artisan tinker --execute='
foreach ([1,21] as $id) {
  $u = \App\Models\User::find($id);
  if (!$u) { echo "user $id tidak ada\n"; continue; }
  $m = \App\Support\UserPayload::extras(null, "my_data", $u);
  $v = \App\Support\UserPayload::extras(null, "user_v1", $u);
  echo "uid $id | my_data colored=" . ($m["colored_name"] ?? "-") . " flag=" . json_encode($m["has_color_name"] ?? null) . "\n";
  echo "uid $id | user_v1 colored=" . ($v["colored_name"] ?? "-") . " flag=" . json_encode($v["has_color_name"] ?? null) . "\n";
}
' 2>&1 | tail -8
echo "DIAG_SELESAI"

echo "== tangga level wealth =="
docker exec -w "$D" "$PHPCT" php artisan tinker --execute='
$rows = \Modules\Levels\Entities\LevelTier::query()->where("type",2)->orderBy("level")->get(["level","exp","img"]);
echo "jumlah=" . $rows->count() . " maxlevel=" . ($rows->max("level") ?: 0) . "\n";
foreach ($rows->take(-4) as $r) { echo "lv" . $r->level . " exp=" . $r->exp . " img=" . ($r->img ?: "-") . "\n"; }
$sc = \App\Support\Uploads\UploadScopes::get("levels_badges");
echo "scope=" . json_encode($sc) . "\n";
' 2>&1 | tail -8
echo "DIAG_SELESAI2"
