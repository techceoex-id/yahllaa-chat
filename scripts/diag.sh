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

echo "== khasbck payload & banner =="
docker exec -w "$D" "$PHPCT" sh -lc 'grep -rn "banner" Modules/LuckyCashback --include=*.php | head -12' 2>&1
docker exec -w "$D" "$PHPCT" sh -lc 'f=$(grep -rl "function payload" Modules/LuckyCashback --include=*.php | head -1); echo "FILE=$f"; sed -n "/function payload/,/^    }/p" "$f" | head -50' 2>&1
docker exec -w "$D" "$PHPCT" php artisan tinker --execute='
echo "tiers=" . json_encode(settings()->get("lucky_cashback_tiers")) . "\n";
echo "banner_min=" . json_encode(settings()->get("lucky_cashback_banner_min")) . "\n";
try { $r = \DB::table("f_lucky_cashback__rounds")->orderByDesc("id")->limit(5)->get();
foreach ($r as $x) { echo "round " . $x->id . " sender=" . $x->sender_id . " win=" . $x->win . " mult=" . ($x->multiplier ?? "-") . "\n"; } } catch (\Throwable $e) { echo "rounds: " . $e->getMessage() . "\n"; }
' 2>&1 | tail -10
docker exec -w "$D" "$PHPCT" php artisan tinker --execute='
$t = \DB::table("f_lucky_cashback__rounds");
echo "total=" . $t->count() . "\n";
$win = \DB::table("f_lucky_cashback__rounds")->where("win", ">", 0);
echo "menang=" . $win->count() . "\n";
$last = \DB::table("f_lucky_cashback__rounds")->where("win", ">", 0)->orderByDesc("id")->first();
echo "menang terakhir=" . ($last ? ($last->created_at . " mult=" . ($last->multiplier ?? "-") . " win=" . $last->win) : "tidak ada") . "\n";
$day = \DB::table("f_lucky_cashback__rounds")->where("created_at", ">", now()->subDay());
echo "24jam: total=" . (clone $day)->count() . " menang=" . (clone $day)->where("win", ">", 0)->count() . "\n";
$all = \Modules\LuckyCashback\Support\LuckyCashbackSettings::all();
echo "enabled=" . json_encode($all["enabled"]) . " return=" . json_encode($all["return_percent"] ?? null) . " tilt=" . json_encode($all["tilt"] ?? null) . "\n";
echo "banner_min_mult=" . json_encode($all["banner_min_multiplier"]) . " banner_min_win=" . json_encode($all["banner_min_win"]) . "\n";
echo "combo_seconds=" . json_encode($all["combo_seconds"] ?? null) . "\n";
' 2>&1 | tail -12
docker exec -w "$D" "$PHPCT" php artisan tinker --execute='
$f = \App\Features\AppCheckFeatures::make()->features();
foreach (["lucky_cashback","lucky_gift","chat","id_khusus","voice_rooms"] as $k) { echo $k . "=" . json_encode($f[$k] ?? "TIDAK ADA") . "\n"; }
echo "jumlah fitur=" . count($f) . "\n";
try { $r = \DB::table("app_features")->pluck("status","slug")->all(); echo "app_features lucky=" . json_encode($r["lucky_cashback"] ?? "tidak ada baris") . "\n"; } catch (\Throwable $e) { echo "app_features: " . $e->getMessage() . "\n"; }
' 2>&1 | tail -10
docker exec -w "$D" "$PHPCT" sh -lc 'grep -rn "banner\|shows_banner" Modules/LuckyCashback --include=*.php | grep -v Settings | head -10' 2>&1
docker exec -w "$D" "$PHPCT" sh -lc 'f=$(grep -rl "function payload" Modules/LuckyCashback/Services Modules/LuckyCashback/Support 2>/dev/null | grep -v Settings | head -1); echo "FILE=$f"; sed -n "/function payload/,/^    }/p" "$f" | head -70' 2>&1
docker exec "$PHPCT" php artisan module:list 2>/dev/null | grep -iE "lucky|voicerooms|emoji|music" | head -6
docker exec -w "$D" "$PHPCT" php artisan tinker --execute='
foreach (\DB::table("f_lucky_cashback__rounds")->orderByDesc("id")->limit(4)->get() as $r) { echo "round " . $r->id . " " . $r->created_at . " win=" . $r->win . " mult=" . ($r->multiplier ?? "-") . "\n"; }
' 2>&1 | tail -5
docker exec -w "$D" "$PHPCT" php artisan tinker --execute='
$t = collect(\DB::select("SHOW TABLES"))->map(fn($r) => array_values((array) $r)[0])->filter(fn($n) => str_contains($n, "game"));
foreach ($t as $n) {
  echo "TABEL " . $n . " baris=" . \DB::table($n)->count() . "\n";
  $cols = \Schema::getColumnListing($n);
  echo " kolom: " . implode(",", $cols) . "\n";
  $q = \DB::table($n);
  $sel = array_values(array_intersect($cols, ["id","name","title","slug","url","link","status","enabled","kind","type"]));
  if ($sel) { foreach ($q->limit(25)->get($sel) as $r) { echo "  " . json_encode($r, JSON_UNESCAPED_SLASHES) . "\n"; } }
}
' 2>&1 | tail -40
echo "DIAG_GAME_SELESAI"
docker exec -w "$D" "$PHPCT" php artisan route:list --path=game 2>/dev/null | sed -n 1,40p | cut -c1-170
docker exec -w "$D" "$PHPCT" sh -lc 'grep -rIl -i "bikini" app Modules routes config resources database public 2>/dev/null | head -12'
docker exec -w "$D" "$PHPCT" php artisan tinker --execute='
foreach (["bikini","greedy","crazyfruit"] as $g) {
  foreach (["/games/$g","/game/$g","/mini-games/$g","/api/games/$g","/api/mini-game/$g","/minigame/$g"] as $path) {
    $c = @file_get_contents("http://127.0.0.1:8000".$path, false, stream_context_create(["http"=>["ignore_errors"=>true,"timeout"=>5]]));
    $code = isset($http_response_header[0]) ? $http_response_header[0] : "-";
    echo str_pad($path, 28) . $code . "\n";
  }
}
' 2>&1 | tail -20
echo "DIAG_GAME2_SELESAI"
docker exec -w "$D" "$PHPCT" sh -lc 'php artisan route:list 2>/dev/null | grep -i "bikini\|mini-game" | cut -c1-175 | head -40'
docker exec -w "$D" "$PHPCT" sh -lc 'for u in /mini-game/bikini/index.html /mini-game/bikini/ /assets/bikini/index.html /api/mini-game/bikini/api/init /api/mini-game/bikini/wave/game/userInfo /api/mini-game/greedy-wallet/api/init; do printf "%-48s" "$u"; curl -s -o /dev/null -w "%{http_code}\n" "http://127.0.0.1:8000$u"; done'
docker exec -w "$D" "$PHPCT" sh -lc 'grep -n "bikini" routes/minigame_wallet.php | head -20; echo ---; grep -n "bikini\|Bikini" app/Http/Controllers/MiniGameWalletController.php | head -15; echo ---; grep -rn "mini-game/bikini\|assets/bikini" public/mini-game/bikini/index.html public/mini-game/bikini/game.js | head -8'
echo "DIAG_GAME3_SELESAI"
docker exec -w "$D" "$PHPCT" sh -lc 'echo "=== minigame_wallet.php ==="; cat routes/minigame_wallet.php | cut -c1-200'
docker exec -w "$D" "$PHPCT" sh -lc 'echo "=== method wallet ==="; grep -n "function " app/Http/Controllers/MiniGameWalletController.php | cut -c1-160'
docker exec -w "$D" "$PHPCT" sh -lc 'echo "=== endpoint dipanggil game bikini ==="; grep -o "BIKINI_CONFIG\.api[^;,)]\{0,40\}\|api+[\"\`'"'"'][^\"\`'"'"']\{1,40\}" public/mini-game/bikini/game.js | sort -u | head -20; grep -o "[\"\`'"'"']/\(me\|init\|spin\|bet\|state\|wallet\|settle\)[^\"\`'"'"']\{0,20\}" public/mini-game/bikini/game.js | sort -u | head'
echo "DIAG_GAME4_SELESAI"
docker exec -w "$D" "$PHPCT" sh -lc 'sed -n 40,135p app/Http/Controllers/MiniGameWalletController.php | cut -c1-190'
docker exec -w "$D" "$PHPCT" sh -lc 'echo "=== pemanggilan fetch di game.js ==="; grep -o "fetch([^)]\{0,120\})" public/mini-game/bikini/game.js | head -8; grep -o ".\{60\}/spin.\{60\}" public/mini-game/bikini/game.js | head -3; grep -o ".\{60\}/balance.\{60\}" public/mini-game/bikini/game.js | head -3; grep -o ".\{50\}BIKINI_CONFIG.\{80\}" public/mini-game/bikini/game.js | head -3'
echo "DIAG_GAME5_SELESAI"
docker exec "$PHPCT" php artisan module:list 2>/dev/null | grep -iE "special" | head -3
docker exec -w "$D" "$PHPCT" php artisan tinker --execute='
$t = collect(\DB::select("SHOW TABLES"))->map(fn($r) => array_values((array) $r)[0])->filter(fn($n) => str_contains($n, "special"));
foreach ($t as $n) { echo $n . " baris=" . \DB::table($n)->count() . " kolom=" . implode(",", \Schema::getColumnListing($n)) . "\n"; }
' 2>&1 | tail -8
docker exec -w "$D" "$PHPCT" sh -lc 'for u in /api/v2/special-ids /admin/special-ids; do printf "%-26s" "$u"; curl -s -o /dev/null -w "%{http_code}\n" "http://127.0.0.1:8000$u"; done; ls Modules/SpecialId 2>/dev/null | head'
echo "DIAG_SPECIALID_SELESAI"
docker exec -w "$D" "$PHPCT" sh -lc 'find Modules/SpecialId -type f | sed "s|Modules/SpecialId/||" | sort | head -40'
docker exec -w "$D" "$PHPCT" sh -lc 'php artisan route:list 2>/dev/null | grep -i "special-id" | cut -c1-150 | head -20'
docker exec -w "$D" "$PHPCT" sh -lc 'grep -rn "plate_level\|capsule_radius" Modules/SpecialId --include=*.php | grep -v "Migration" | head -12 | cut -c1-160'
echo "DIAG_SPECIALID2_SELESAI"
docker exec -w "$D" "$PHPCT" sh -lc 'sed -n 1,90p Modules/SpecialId/Http/Controllers/Api/V1/SpecialIdController.php | cut -c1-180'
docker exec -w "$D" "$PHPCT" php artisan tinker --execute='
$u = \App\Models\User::query()->orderBy("id")->first();
$t = $u->createToken("diag")->plainTextToken;
echo "TOKEN=" . $t . "\n";
' 2>&1 | tail -3 | tee /tmp/tok.txt
echo "DIAG_SPECIALID3_SELESAI"
docker exec -w "$D" "$PHPCT" sh -lc 'grep -rn "base_win\|banner" Modules/LuckyCashback --include=*.php | grep -v Migration | head -25 | cut -c1-180'
docker exec -w "$D" "$PHPCT" php artisan tinker --execute='
$t = collect(\DB::select("SHOW TABLES"))->map(fn($r) => array_values((array) $r)[0])->filter(fn($n) => str_contains($n, "lucky"));
foreach ($t as $n) { echo "TABEL " . $n . " kolom=" . implode(",", \Schema::getColumnListing($n)) . "\n"; }
' 2>&1 | tail -6
echo "DIAG_LC2_SELESAI"
docker exec -w "$D" "$PHPCT" sh -lc 'sed -n 120,215p Modules/LuckyCashback/Services/LuckyCashbackRoundService.php | cut -c1-180'
docker exec -w "$D" "$PHPCT" php artisan tinker --execute='
$all = app(\Modules\LuckyCashback\Support\LuckyCashbackSettings::class)->all();
echo json_encode($all, JSON_UNESCAPED_SLASHES) . "\n";
$rows = \DB::table("f_lucky_cashback__rounds")->orderByDesc("id")->limit(8)->get(["id","number","cost","multiplier","win","base_win","created_at"]);
foreach ($rows as $r) { echo json_encode($r, JSON_UNESCAPED_SLASHES) . "\n"; }
' 2>&1 | tail -12
echo "DIAG_LC3_SELESAI"
docker exec -w "$D" "$PHPCT" sh -lc 'grep -rln "Store Types\|store_types\|StoreTypes" app Modules routes config 2>/dev/null | head -12'
docker exec -w "$D" "$PHPCT" php artisan tinker --execute='
$t = collect(\DB::select("SHOW TABLES"))->map(fn($r) => array_values((array) $r)[0])->filter(fn($n) => preg_match("/store_type|mall_type|ware_type|product_type/", $n));
foreach ($t as $n) { echo "TABEL " . $n . " baris=" . \DB::table($n)->count() . " kolom=" . implode(",", \Schema::getColumnListing($n)) . "\n"; foreach (\DB::table($n)->limit(30)->get() as $r) echo "  " . json_encode($r, JSON_UNESCAPED_UNICODE|JSON_UNESCAPED_SLASHES) . "\n"; }
' 2>&1 | tail -45 | cut -c1-260
echo "DIAG_STORETYPE_SELESAI"
docker exec -w "$D" "$PHPCT" sh -lc 'wc -l Modules/Mall/Services/StoreTypes.php; sed -n 1,170p Modules/Mall/Services/StoreTypes.php | cut -c1-190'
docker exec -w "$D" "$PHPCT" sh -lc 'echo "=== provider ==="; grep -n "StoreTypes\|extend\|register(" Modules/Mall/Providers/MallServiceProvider.php | head -15 | cut -c1-170'
echo "DIAG_STORETYPE2_SELESAI"
docker exec -w "$D" "$PHPCT" sh -lc 'cat Modules/SpecialId/Providers/SpecialIdServiceProvider.php | cut -c1-200; echo "=== feature.json ==="; cat Modules/SpecialId/feature.json'
docker exec -w "$D" "$PHPCT" sh -lc 'echo "=== contoh modul lain yang offer() ==="; grep -rn "StoreTypes::offer" Modules app --include=*.php | cut -c1-230 | head -8'
docker exec -w "$D" "$PHPCT" sh -lc 'echo "=== enum WareType ==="; grep -n "case \|= [0-9]" Modules/Mall/Enums/WareType.php | head -40'
echo "DIAG_STORETYPE3_SELESAI"
docker exec -w "$D" "$PHPCT" sh -lc 'echo "=== rute modul ==="; cat Modules/SpecialId/Routes/api.php | cut -c1-160; echo "=== metode controller api ==="; grep -n "public function" Modules/SpecialId/Http/Controllers/Api/V1/SpecialIdController.php | cut -c1-120; echo "=== metode service ==="; grep -n "public static function\|public function" Modules/SpecialId/Services/SpecialIds.php | cut -c1-120'
echo "DIAG_SID_API_SELESAI"
docker exec -w "$D" "$PHPCT" php artisan tinker --execute='
echo "admin_menu kolom=" . implode(",", \Schema::getColumnListing("admin_menu")) . "\n";
foreach (\DB::table("admin_menu")->where("uri","like","special-id%")->get() as $r) echo json_encode($r, JSON_UNESCAPED_SLASHES) . "\n";
echo "--- contoh baris badge ---\n";
foreach (\DB::table("admin_menu")->where("uri","like","badge%")->limit(4)->get() as $r) echo json_encode($r, JSON_UNESCAPED_SLASHES) . "\n";
echo "--- izin special ---\n";
foreach (\DB::table("admin_permissions")->where("slug","like","%special-id%")->get() as $r) echo json_encode($r, JSON_UNESCAPED_SLASHES) . "\n";
' 2>&1 | tail -22 | cut -c1-300
echo "DIAG_MENU_SELESAI"
docker exec -w "$D" "$PHPCT" sh -lc 'php artisan module:list 2>/dev/null | grep -iE "game" | cut -c1-90; echo "--- versi modul game ---"; for f in /app/Modules/Games/module.json /app/Modules/GamesUtd/module.json /app/Modules/Game/module.json; do [ -f "$f" ] && echo "$f: $(grep -o "\"version\"[^,]*" $f | head -1)"; done; echo "--- feature games ---"; php artisan tinker --execute="echo \"switch_games=\".json_encode(\App\Services\AppFeatureService::isEnable(\"games\")).\" games_utd=\".json_encode(\App\Services\AppFeatureService::isEnable(\"games_utd\"));" 2>&1 | tail -2'
echo "DIAG_GAMES_SELESAI"
docker exec -w "$D" "$PHPCT" sh -lc 'echo "versi terpasang: $(grep -o "\"version\": *\"[^\"]*\"" /app/Modules/GamesUtd/feature.json | head -1)"; echo "file: $(ls /app/Modules/GamesUtd | tr "\n" " ")"; echo "--- rute game api ---"; php artisan route:list 2>/dev/null | grep -icE "games"; echo "--- tabel ---"; php artisan tinker --execute="echo implode(\",\", array_slice(collect(\\DB::select(\"SHOW TABLES\"))->map(fn(\$r)=>array_values((array)\$r)[0])->filter(fn(\$n)=>str_contains(\$n,\"game\"))->values()->all(),0,12));" 2>&1 | tail -2'
echo "DIAG_GAMES2_SELESAI"
docker exec -w "$D" "$PHPCT" sh -lc 'php artisan list 2>/dev/null | grep -E "^  feature:|^  games" | head -20; echo "--- upgrade tasks paket baru ---"; ls /tmp/gu/server/Database/UpgradeTasks 2>/dev/null | head'
echo "DIAG_CMD_SELESAI"
docker exec -w "$D" "$PHPCT" sh -lc 'php artisan feature:catalogue vipcenter 2>&1 | tail -8; echo "--- status file ---"; grep -o "\"VipCenter\": *[a-z]*" storage/app/modules_statuses.json 2>/dev/null | head -2; echo "--- rute game ---"; php artisan route:list 2>/dev/null | grep -icE "games|game"'
echo "DIAG_VIPC_SELESAI"
docker exec -w "$D" "$PHPCT" sh -lc 'echo "mall: $(grep -o "\"version\": *\"[^\"]*\"" /app/Modules/Mall/feature.json | head -1)"; php artisan module:list 2>/dev/null | grep -cE "\[Enabled\]"; php artisan module:list 2>/dev/null | grep -E "\[Disabled\]" | head -5; echo "--- appgo:sync ---"; php artisan appgo:sync 2>&1 | tail -6'
echo "DIAG_CEK_SELESAI"
docker exec -w "$D" "$PHPCT" sh -lc 'php artisan appgo:sync 2>&1 | grep -B6 -A10 -i "panel rows\|integrity" | head -40'
echo "DIAG_SYNC2_SELESAI"
docker exec -w "$D" "$PHPCT" sh -lc 'echo "--- feature:cache ---"; php artisan feature:cache 2>&1 | tail -6; echo "--- registry mall ---"; grep -o "\"mall\"[^}]*" bootstrap/cache/features.php 2>/dev/null | head -2; grep -o "2\.1\.1[0-9][0-9]" bootstrap/cache/features.php 2>/dev/null | sort -u | head -5; echo "--- db app_features mall ---"; php artisan tinker --execute="echo json_encode(\\DB::table(\"app_features\")->where(\"slug\",\"mall\")->get([\"slug\",\"version\",\"status\"]));" 2>&1 | tail -2'
echo "DIAG_REG_SELESAI"
docker exec -w "$D" "$PHPCT" sh -lc 'php artisan module:list 2>/dev/null | grep -iE "vip|specialid" | head -6; echo "--- status file ---"; grep -oE "\"(Vip|VipCenter|SpecialId)\": *[a-z]+" storage/app/modules_statuses.json | head -5; echo "--- cek katalog vip ---"; php artisan feature:catalogue vip 2>&1 | tail -4'
echo "DIAG_VIP2_SELESAI"
docker exec -w "$D" "$PHPCT" php artisan tinker --execute='
$f = \App\Features\AppCheckFeatures::make()->features();
foreach (["id_khusus","lencana","mall","vipcenter"] as $k) { echo $k . "=" . json_encode($f[$k] ?? "TIDAK ADA") . "\n"; }
echo "jumlah=" . count($f) . "\n";
try { $r = \DB::table("app_features")->where("slug","id_khusus")->first(); echo "baris app_features: " . json_encode($r) . "\n"; } catch (\Throwable $e) { echo "err " . $e->getMessage() . "\n"; }
echo "nama=" . __("id_khusus::feature.name") . " | " . __("id_khusus::feature.description") . "\n";
' 2>&1 | tail -8
echo "DIAG_IDKHUSUS_SELESAI"
docker exec -w "$D" "$PHPCT" sh -lc 'echo "=== route ==="; grep -n "lucky-cashback" /app/Modules/LuckyCashback/Routes/api.php | head -6; echo "=== payload keys ==="; grep -rn "round_id\|base_win\|banner" /app/Modules/LuckyCashback --include=*.php | head -12; echo "=== versi modul ==="; grep -o "\"version\": *\"[^\"]*\"" /app/Modules/LuckyCashback/feature.json | head -1'
echo "DIAG_LUCKY_SELESAI"
echo "DIAG_KHASBCK_SELESAI"

echo "=== WHATSAPP PASANG ==="
docker exec -w "$D" "$PHPCT" sh -lc "echo 'PD9waHAKCnVzZSBJbGx1bWluYXRlXEh0dHBcUmVxdWVzdDsKdXNlIElsbHVtaW5hdGVcU3VwcG9ydFxGYWNhZGVzXEh0dHA7CnVzZSBJbGx1bWluYXRlXFN1cHBvcnRcRmFjYWRlc1xMb2c7CnVzZSBJbGx1bWluYXRlXFN1cHBvcnRcRmFjYWRlc1xSb3V0ZTsKCi8qCiAqIFdoYXRzQXBwIENsb3VkIEFQSSAoTWV0YSkuIERpcGFrYWkgdW50dWsga29uZmlybWFzaSBvcmRlciBkYW4gbm90aWZpa2FzaSBkYXJpCiAqIHNlcnZlci4gS3JlZGVuc2lhbCBkaWFtYmlsIGRhcmkgLmVudiBzdXBheWEgdG9rZW4gYmlzYSBkaWdhbnRpIHRhbnBhIGRlcGxveToKICogV0hBVFNBUFBfUEhPTkVfTlVNQkVSX0lELCBXSEFUU0FQUF9UT0tFTiwgV0hBVFNBUFBfVkVSSUZZX1RPS0VOLCBXSEFUU0FQUF9TRU5EX0tFWS4KICovCgpSb3V0ZTo6Z2V0KCd3ZWJob29rL3doYXRzYXBwJywgZnVuY3Rpb24gKFJlcXVlc3QgJHIpIHsKICAgICR2ZXJpZnkgPSAoc3RyaW5nKSBlbnYoJ1dIQVRTQVBQX1ZFUklGWV9UT0tFTicsICcnKTsKICAgICRtb2RlID0gJHItPnF1ZXJ5KCdodWJfbW9kZScpID8/ICRyLT5xdWVyeSgnaHViLm1vZGUnKTsKICAgICR0b2tlbiA9ICRyLT5xdWVyeSgnaHViX3ZlcmlmeV90b2tlbicpID8/ICRyLT5xdWVyeSgnaHViLnZlcmlmeV90b2tlbicpOwogICAgJGNoYWxsZW5nZSA9ICRyLT5xdWVyeSgnaHViX2NoYWxsZW5nZScpID8/ICRyLT5xdWVyeSgnaHViLmNoYWxsZW5nZScpOwoKICAgIGlmICgkdmVyaWZ5ICE9PSAnJyAmJiAkbW9kZSA9PT0gJ3N1YnNjcmliZScgJiYgaGFzaF9lcXVhbHMoJHZlcmlmeSwgKHN0cmluZykgJHRva2VuKSkgewogICAgICAgIHJldHVybiByZXNwb25zZSgoc3RyaW5nKSAkY2hhbGxlbmdlLCAyMDApOwogICAgfQoKICAgIHJldHVybiByZXNwb25zZSgnZm9yYmlkZGVuJywgNDAzKTsKfSk7CgpSb3V0ZTo6cG9zdCgnd2ViaG9vay93aGF0c2FwcCcsIGZ1bmN0aW9uIChSZXF1ZXN0ICRyKSB7CiAgICBMb2c6OmluZm8oJ3dhX3dlYmhvb2snLCBbJ3BheWxvYWQnID0+ICRyLT5hbGwoKV0pOwoKICAgIHJldHVybiByZXNwb25zZSgnb2snLCAyMDApOwp9KTsKClJvdXRlOjpwb3N0KCd3aGF0c2FwcC9zZW5kJywgZnVuY3Rpb24gKFJlcXVlc3QgJHIpIHsKICAgICRrZXkgPSAoc3RyaW5nKSBlbnYoJ1dIQVRTQVBQX1NFTkRfS0VZJywgJycpOwogICAgaWYgKCRrZXkgIT09ICcnICYmICFoYXNoX2VxdWFscygka2V5LCAoc3RyaW5nKSAkci0+aGVhZGVyKCdYLVdBLUtleScpKSkgewogICAgICAgIHJldHVybiByZXNwb25zZSgpLT5qc29uKFsnb2snID0+IGZhbHNlLCAnZXJyb3InID0+ICdrdW5jaSBzYWxhaCddLCA0MDMpOwogICAgfQoKICAgICRkYXRhID0gJHItPnZhbGlkYXRlKFsKICAgICAgICAndG8nID0+ICdyZXF1aXJlZHxzdHJpbmd8bWF4OjIwJywKICAgICAgICAndGV4dCcgPT4gJ251bGxhYmxlfHN0cmluZ3xtYXg6NDAwMCcsCiAgICAgICAgJ3RlbXBsYXRlJyA9PiAnbnVsbGFibGV8c3RyaW5nfG1heDoxMjAnLAogICAgICAgICdsYW5nJyA9PiAnbnVsbGFibGV8c3RyaW5nfG1heDoxMCcsCiAgICAgICAgJ3BhcmFtcycgPT4gJ251bGxhYmxlfGFycmF5JywKICAgIF0pOwoKICAgICRwaG9uZUlkID0gKHN0cmluZykgZW52KCdXSEFUU0FQUF9QSE9ORV9OVU1CRVJfSUQnLCAnJyk7CiAgICAkdG9rZW4gPSAoc3RyaW5nKSBlbnYoJ1dIQVRTQVBQX1RPS0VOJywgJycpOwogICAgaWYgKCRwaG9uZUlkID09PSAnJyB8fCAkdG9rZW4gPT09ICcnKSB7CiAgICAgICAgcmV0dXJuIHJlc3BvbnNlKCktPmpzb24oWydvaycgPT4gZmFsc2UsICdlcnJvcicgPT4gJ3doYXRzYXBwIGJlbHVtIGRpa29uZmlndXJhc2knXSwgNTAzKTsKICAgIH0KCiAgICAkdG8gPSBwcmVnX3JlcGxhY2UoJy9cRC8nLCAnJywgJGRhdGFbJ3RvJ10pOwogICAgJHBheWxvYWQgPSBbCiAgICAgICAgJ21lc3NhZ2luZ19wcm9kdWN0JyA9PiAnd2hhdHNhcHAnLAogICAgICAgICdyZWNpcGllbnRfdHlwZScgPT4gJ2luZGl2aWR1YWwnLAogICAgICAgICd0bycgPT4gJHRvLAogICAgXTsKCiAgICBpZiAoIWVtcHR5KCRkYXRhWyd0ZW1wbGF0ZSddKSkgewogICAgICAgICRwYXlsb2FkWyd0eXBlJ10gPSAndGVtcGxhdGUnOwogICAgICAgICRwYXlsb2FkWyd0ZW1wbGF0ZSddID0gWwogICAgICAgICAgICAnbmFtZScgPT4gJGRhdGFbJ3RlbXBsYXRlJ10sCiAgICAgICAgICAgICdsYW5ndWFnZScgPT4gWydjb2RlJyA9PiAkZGF0YVsnbGFuZyddID8/ICdlbl9VUyddLAogICAgICAgIF07CiAgICAgICAgJHBhcmFtcyA9IGFycmF5X3ZhbHVlcyhhcnJheV9maWx0ZXIoKGFycmF5KSAoJGRhdGFbJ3BhcmFtcyddID8/IFtdKSwgZm4gKCR2KSA9PiAkdiAhPT0gbnVsbCAmJiAkdiAhPT0gJycpKTsKICAgICAgICBpZiAoJHBhcmFtcykgewogICAgICAgICAgICAkcGF5bG9hZFsndGVtcGxhdGUnXVsnY29tcG9uZW50cyddID0gW1sKICAgICAgICAgICAgICAgICd0eXBlJyA9PiAnYm9keScsCiAgICAgICAgICAgICAgICAncGFyYW1ldGVycycgPT4gYXJyYXlfbWFwKGZuICgkdikgPT4gWyd0eXBlJyA9PiAndGV4dCcsICd0ZXh0JyA9PiAoc3RyaW5nKSAkdl0sICRwYXJhbXMpLAogICAgICAgICAgICBdXTsKICAgICAgICB9CiAgICB9IGVsc2UgewogICAgICAgIGlmIChlbXB0eSgkZGF0YVsndGV4dCddKSkgewogICAgICAgICAgICByZXR1cm4gcmVzcG9uc2UoKS0+anNvbihbJ29rJyA9PiBmYWxzZSwgJ2Vycm9yJyA9PiAnaXNpIHRleHQgYXRhdSB0ZW1wbGF0ZSddLCA0MjIpOwogICAgICAgIH0KICAgICAgICAkcGF5bG9hZFsndHlwZSddID0gJ3RleHQnOwogICAgICAgICRwYXlsb2FkWyd0ZXh0J10gPSBbJ3ByZXZpZXdfdXJsJyA9PiBmYWxzZSwgJ2JvZHknID0+ICRkYXRhWyd0ZXh0J11dOwogICAgfQoKICAgICRyZXMgPSBIdHRwOjp3aXRoVG9rZW4oJHRva2VuKS0+dGltZW91dCgyMCkKICAgICAgICAtPnBvc3QoImh0dHBzOi8vZ3JhcGguZmFjZWJvb2suY29tL3YyMS4wL3skcGhvbmVJZH0vbWVzc2FnZXMiLCAkcGF5bG9hZCk7CgogICAgcmV0dXJuIHJlc3BvbnNlKCktPmpzb24oWwogICAgICAgICdvaycgPT4gJHJlcy0+c3VjY2Vzc2Z1bCgpLAogICAgICAgICdzdGF0dXMnID0+ICRyZXMtPnN0YXR1cygpLAogICAgICAgICdib2R5JyA9PiAkcmVzLT5qc29uKCksCiAgICBdLCAkcmVzLT5zdWNjZXNzZnVsKCkgPyAyMDAgOiA0MjIpOwp9KS0+bWlkZGxld2FyZSgndGhyb3R0bGU6MzAsMScpOwo=' | base64 -d > $D/routes/whatsapp.php"
docker exec -w "$D" "$PHPCT" sh -lc "grep -q 'whatsapp.php' $D/routes/api.php || echo \"require __DIR__ . '/whatsapp.php';\" >> $D/routes/api.php"
docker exec -w "$D" "$PHPCT" sh -lc "grep -n 'whatsapp.php' $D/routes/api.php"
docker exec -w "$D" "$PHPCT" php -l "$D/routes/whatsapp.php"
docker exec -w "$D" "$PHPCT" sh -lc "tail -6 $D/routes/api.php; ls -la $D/.env 2>/dev/null || echo 'ENV_TIDAK_ADA'; ls -la $D/../.env 2>/dev/null | head -2"
if [ -n "${WA_TOKEN:-}" ]; then
  printf 'WHATSAPP_PHONE_NUMBER_ID=%s\nWHATSAPP_TOKEN=%s\nWHATSAPP_VERIFY_TOKEN=%s\nWHATSAPP_SEND_KEY=%s\n' "${WA_PHONE_ID:-1508159965711678}" "$WA_TOKEN" "${WA_VERIFY:-yahllaa_wa_2026}" "yahllaa-send-2026" > /tmp/wa.env
  docker cp /tmp/wa.env "$PHPCT:$D/.env.wa" >/dev/null
  docker exec -w "$D" "$PHPCT" sh -lc "cd $D && cp -n .env .env.bak.wa 2>/dev/null; sed -i '/^WHATSAPP_/d' .env 2>/dev/null || touch .env; cat .env.wa >> .env; rm -f .env.wa; echo baris-wa=\$(grep -c '^WHATSAPP_' .env)"
  rm -f /tmp/wa.env
else
  echo "WA_TOKEN tidak terkirim"
fi
docker exec -w "$D" "$PHPCT" php artisan optimize:clear --no-interaction < /dev/null >/dev/null 2>&1 || true
docker exec -w "$D" "$PHPCT" php artisan octane:reload < /dev/null >/dev/null 2>&1 || true
docker exec -w "$D" "$PHPCT" php artisan route:list --path=whatsapp --no-interaction 2>&1 | head -8
docker exec -w "$D" "$PHPCT" sh -lc 'curl -s -o /dev/null -w "webhook-verify %{http_code}\n" "http://127.0.0.1:8000/api/webhook/whatsapp?hub.mode=subscribe&hub.verify_token=yahllaa_wa_2026&hub.challenge=123"'
docker exec -w "$D" "$PHPCT" sh -lc 'curl -s -m 25 -X POST http://127.0.0.1:8000/api/whatsapp/send -H "Content-Type: application/json" -H "X-WA-Key: yahllaa-send-2026" -d "{\"to\":\"6285282656572\",\"template\":\"hello_world\",\"lang\":\"en_US\"}"'
echo
echo "=== LOG WEBHOOK WA ==="
docker exec -w "$D" "$PHPCT" sh -lc "ls -t storage/logs/*.log 2>/dev/null | head -2 | xargs -r grep -h wa_webhook 2>/dev/null | tail -12" | cut -c1-700
echo "=== SELESAI LOG ==="
echo "DIAG_WHATSAPP_SELESAI"
