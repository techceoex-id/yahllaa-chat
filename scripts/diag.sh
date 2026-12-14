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

echo "=== PULIH ROOM ==="
docker exec -w "$D" "$PHPCT" sh -lc "mkdir -p /app/Modules/VoiceRooms/Lang/en /app/Modules/VoiceRooms/Lang/id && echo 'PD9waHAKCmRlY2xhcmUoc3RyaWN0X3R5cGVzPTEpOwoKcmV0dXJuIFsKICAgICdiYW5fZXhwaXJlZCcgPT4gJ1lvdXIgYmFuIGhhcyBleHBpcmVkJywKICAgICdibG9jaycgPT4gJ0Jsb2NrJywKICAgICdjaGFyaXNtYV9taXNzaW5nX293bmVyX2lkJyA9PiAnVGhlIG93bmVyIGlkIGlzIG1pc3NpbmcnLAogICAgJ2NoYXJpc21hX3Jvb21fbm90X2ZvdW5kJyA9PiAnUm9vbSBub3QgZm91bmQnLAogICAgJ2NoYXJpc21hX3lvdV9kb250X2hhdmVfcGVybWlzc2lvbicgPT4gJ1lvdSBkbyBub3QgaGF2ZSBwZXJtaXNzaW9uJywKICAgICdmcmVlel9jaGFyZ2UnID0+ICdGcmVlemUgY2hhcmdlJywKICAgICdqb2luZWQnID0+ICdKb2luZWQnLAogICAgJ2tpY2tlZCcgPT4gJ0tpY2tlZCcsCiAgICAncGVybWFuZW50JyA9PiAnUGVybWFuZW50JywKICAgICdyb29tX2xldmVsJyA9PiAnUm9vbSBsZXZlbCcsCiAgICAndXBkYXRlZF9zdWNjZXNzZnVsbHknID0+ICdVcGRhdGVkIHN1Y2Nlc3NmdWxseScsCiAgICAneW91JyA9PiAnWW91JywKXTsK' | base64 -d > /app/Modules/VoiceRooms/Lang/en/api.php && echo 'PD9waHAKCmRlY2xhcmUoc3RyaWN0X3R5cGVzPTEpOwoKcmV0dXJuIFsKICAgICdiYW5fZXhwaXJlZCcgPT4gJ0Jhbm5lZCBrYW11IHN1ZGFoIGJlcmFraGlyJywKICAgICdibG9jaycgPT4gJ0Jsb2tpcicsCiAgICAnY2hhcmlzbWFfbWlzc2luZ19vd25lcl9pZCcgPT4gJ0lEIHBlbWlsaWsgYmVsdW0gZGlpc2knLAogICAgJ2NoYXJpc21hX3Jvb21fbm90X2ZvdW5kJyA9PiAnUm9vbSB0aWRhayBkaXRlbXVrYW4nLAogICAgJ2NoYXJpc21hX3lvdV9kb250X2hhdmVfcGVybWlzc2lvbicgPT4gJ0thbXUgdGlkYWsgcHVueWEgaXppbicsCiAgICAnZnJlZXpfY2hhcmdlJyA9PiAnQmlheWEgZnJlZXplJywKICAgICdqb2luZWQnID0+ICdTdWRhaCBtYXN1aycsCiAgICAna2lja2VkJyA9PiAnRGlrZWx1YXJrYW4nLAogICAgJ3Blcm1hbmVudCcgPT4gJ1Blcm1hbmVuJywKICAgICdyb29tX2xldmVsJyA9PiAnTGV2ZWwgcm9vbScsCiAgICAndXBkYXRlZF9zdWNjZXNzZnVsbHknID0+ICdCZXJoYXNpbCBkaXBlcmJhcnVpJywKICAgICd5b3UnID0+ICdLYW11JywKXTsK' | base64 -d > /app/Modules/VoiceRooms/Lang/id/api.php && echo lang-ditulis && ls /app/Modules/VoiceRooms/Lang/en"
docker exec -w "$D" "$PHPCT" php -r '
$f="/app/Modules/VoiceRooms/feature.json";
$d=json_decode((string) file_get_contents($f), true);
if (!isset($d["slots"]["data"]["tables"]) || !is_array($d["slots"]["data"]["tables"])) { $d["slots"]["data"]["tables"]=[]; }
if (!in_array("charisma_levels", $d["slots"]["data"]["tables"], true)) { $d["slots"]["data"]["tables"][]="charisma_levels"; }
file_put_contents($f, json_encode($d, JSON_PRETTY_PRINT|JSON_UNESCAPED_SLASHES|JSON_UNESCAPED_UNICODE)."\n");
echo "tabel-charisma-tercatat\n";'
docker exec -w "$D" -e FEATURE_LOCAL_SIGNING_KEY=/var/local/keys/local-signing.key "$PHPCT" php artisan feature:catalogue voice_rooms --sign-local --no-interaction < /dev/null 2>&1 | tail -5
docker exec -w "$D" "$PHPCT" php artisan module:enable VoiceRooms --no-interaction < /dev/null 2>&1 | tail -1
docker exec -w "$D" "$PHPCT" php artisan module:enable Emoji --no-interaction < /dev/null 2>&1 | tail -1
docker exec -w "$D" "$PHPCT" php artisan module:enable Music --no-interaction < /dev/null 2>&1 | tail -1
docker exec -w "$D" "$PHPCT" php artisan optimize:clear --no-interaction < /dev/null >/dev/null 2>&1 || true
docker exec -w "$D" "$PHPCT" php artisan feature:cache --no-interaction < /dev/null >/dev/null 2>&1 || true
docker exec -w "$D" "$PHPCT" php artisan octane:reload < /dev/null >/dev/null 2>&1 || true
docker exec -w "$D" "$PHPCT" php artisan module:list 2>/dev/null | grep -iE "VoiceRooms|LuckyCashback|SpecialId|Emoji|Music" | head -6
docker exec -w "$D" "$PHPCT" sh -lc 'curl -s -m 10 -o /dev/null -w "rooms-dalam %{http_code}\n" http://127.0.0.1:8000/api/rooms'
echo "DIAG_PULIH_ROOM_SELESAI"
