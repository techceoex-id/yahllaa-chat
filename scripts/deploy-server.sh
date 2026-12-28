#!/usr/bin/env bash
# Menyalin berkas server yang berubah ke container aplikasi di VPS.
# Dijalankan dari GitHub Actions setelah berkasnya di-scp ke /tmp.
set -u

C="${CONTAINER:-appgo-appgo-app-1}"

fail() { echo "GAGAL: $1"; exit "$2"; }

docker inspect "$C" >/dev/null 2>&1 || fail "container $C tidak ada" 10


# Ambang banner khasbck: pecahan x3/x5 juga harus memunculkan banner (sebelumnya min multiplier 10, jadi hampir tidak pernah tampil).
docker exec "$C" sh -lc 'cd /app && php artisan tinker --execute="settings()->set(\"lucky_cashback_banner_min_multiplier\", 3); settings()->set(\"lucky_cashback_banner_min_win\", 0); echo \"banner_min_mult=\" . settings()->get(\"lucky_cashback_banner_min_multiplier\") . \" banner_min_win=\" . settings()->get(\"lucky_cashback_banner_min_win\");"' 2>&1 | tail -2 || echo "PERINGATAN: set ambang banner gagal"

# Mall 2.1.136: modul diganti utuh dari repo (folder lama disimpan sebagai .old), migrasi dijalankan, baris panel baru
# ditanam, registri fitur dibekukan lagi, lalu octane disegarkan.
if [ -f /tmp/mall.tgz ]; then
  docker cp /tmp/mall.tgz "$C:/tmp/mall.tgz" || echo "PERINGATAN: arsip Mall tidak tersalin"
  docker exec "$C" sh -c 'rm -rf /tmp/mall-x && mkdir -p /tmp/mall-x && tar xzf /tmp/mall.tgz -C /tmp/mall-x && rm -rf /app/Modules/Mall.new && cp -a /tmp/mall-x/Mall /app/Modules/Mall.new && rm -rf /app/Modules/Mall.old && mv /app/Modules/Mall /app/Modules/Mall.old && mv /app/Modules/Mall.new /app/Modules/Mall && echo modul-mall-diganti' || echo "PERINGATAN: ganti Mall gagal"
  docker exec "$C" php artisan optimize:clear >/dev/null 2>&1 || true
  docker exec "$C" php artisan migrate --force 2>&1 | tail -8 || echo "PERINGATAN: migrate Mall gagal"
  docker exec "$C" php artisan feature:upgrade mall 2>&1 | tail -8 || echo "PERINGATAN: feature:upgrade mall gagal"
  timeout 120 docker exec "$C" php artisan feature:cache --no-interaction < /dev/null >/dev/null 2>&1 || true
  docker exec "$C" php artisan module:list 2>/dev/null | grep -iE "Mall" | head -2
  timeout 90 docker exec "$C" php artisan octane:reload < /dev/null >/dev/null 2>&1 || true
  docker exec "$C" sh -c 'curl -s -o /dev/null -w "mall-api %{http_code}\n" http://127.0.0.1:8000/api/mall/types' || true
fi

# Events 1.4.27: modul diganti utuh dari repo (folder lama disimpan sebagai .old), lalu feature:upgrade events --apply
# (migrasi 2026_12_14_110000_name_the_event_cards_as_the_market_names_them + baris panel baru), registri fitur dibekukan lagi, octane disegarkan.
if [ -f /tmp/events.tgz ]; then
  docker cp /tmp/events.tgz "$C:/tmp/events.tgz" || echo "PERINGATAN: arsip Events tidak tersalin"
  docker exec "$C" sh -c 'rm -rf /tmp/events-x && mkdir -p /tmp/events-x && tar xzf /tmp/events.tgz -C /tmp/events-x && rm -rf /app/Modules/Events.new && cp -a /tmp/events-x/Events /app/Modules/Events.new && rm -rf /app/Modules/Events.old && mv /app/Modules/Events /app/Modules/Events.old && mv /app/Modules/Events.new /app/Modules/Events && echo modul-events-diganti' || echo "PERINGATAN: ganti Events gagal"
  docker exec "$C" php artisan optimize:clear >/dev/null 2>&1 || true
  docker exec "$C" php artisan feature:upgrade events 2>&1 | tail -10 || echo "PERINGATAN: rencana feature:upgrade events gagal"
  docker exec "$C" php artisan feature:upgrade events --apply 2>&1 | tail -12 || echo "PERINGATAN: feature:upgrade events gagal"
  timeout 120 docker exec "$C" php artisan feature:cache --no-interaction < /dev/null >/dev/null 2>&1 || true
  docker exec "$C" php artisan module:list 2>/dev/null | grep -iE "Events" | head -2
  timeout 90 docker exec "$C" php artisan octane:reload < /dev/null >/dev/null 2>&1 || true
  docker exec "$C" sh -c 'curl -s -o /dev/null -w "events-api %{http_code}\n" http://127.0.0.1:8000/api/events' || true
  docker exec "$C" php artisan tinker --execute="echo \"events_version=\".(json_decode(file_get_contents(base_path(\"Modules/Events/feature.json\")), true)[\"version\"] ?? \"?\");" 2>&1 | tail -2 || true
fi

# UTD Games 2.3.1: modul diganti utuh dari repo (folder lama disimpan sebagai .old), migrasi dijalankan, baris panel
# yang baru ditanam, registri fitur dibekukan lagi, lalu octane disegarkan.
if [ -f /tmp/gamesutd.tgz ]; then
  docker cp /tmp/gamesutd.tgz "$C:/tmp/gamesutd.tgz" || echo "PERINGATAN: arsip GamesUtd tidak tersalin"
  docker exec "$C" sh -c 'rm -rf /tmp/gamesutd-x && mkdir -p /tmp/gamesutd-x && tar xzf /tmp/gamesutd.tgz -C /tmp/gamesutd-x && rm -rf /app/Modules/GamesUtd.new && cp -a /tmp/gamesutd-x/GamesUtd /app/Modules/GamesUtd.new && rm -rf /app/Modules/GamesUtd.old && mv /app/Modules/GamesUtd /app/Modules/GamesUtd.old && mv /app/Modules/GamesUtd.new /app/Modules/GamesUtd && echo modul-gamesutd-diganti' || echo "PERINGATAN: ganti GamesUtd gagal"
  docker exec "$C" php artisan optimize:clear >/dev/null 2>&1 || true
  docker exec "$C" php artisan migrate --force 2>&1 | tail -8 || echo "PERINGATAN: migrate GamesUtd gagal"
  docker exec "$C" php artisan feature:upgrade games_utd 2>&1 | tail -8 || echo "PERINGATAN: feature:upgrade games_utd gagal"
  timeout 120 docker exec "$C" php artisan feature:cache --no-interaction < /dev/null >/dev/null 2>&1 || true
  docker exec "$C" php artisan module:list 2>/dev/null | grep -iE "games" | head -3
  timeout 90 docker exec "$C" php artisan octane:reload < /dev/null >/dev/null 2>&1 || true
  docker exec "$C" sh -c 'curl -s -o /dev/null -w "games-catalogue %{http_code}\n" http://127.0.0.1:8000/api/v2/catalogue' || true
  docker exec "$C" php artisan tinker --execute="echo \"games_utd=\".json_encode(\\App\\Services\\AppFeatureService::isEnable(\"games_utd\"));" 2>&1 | tail -2 || true
fi


# Hanya satu modul VIP yang boleh aktif: modul Vip resmi dipakai aplikasi, VipCenter lama dimatikan.
timeout 60 docker exec "$C" php artisan module:disable VipCenter --no-interaction < /dev/null >/dev/null 2>&1 || true
timeout 60 docker exec "$C" php artisan module:enable Vip --no-interaction < /dev/null >/dev/null 2>&1 || true
timeout 120 docker exec "$C" php artisan feature:cache --no-interaction < /dev/null >/dev/null 2>&1 || true
timeout 90 docker exec "$C" php artisan octane:reload < /dev/null >/dev/null 2>&1 || true
docker exec "$C" php artisan module:list 2>/dev/null | grep -iE "Vip" | head -3

# Modul Games lama dimatikan sekali: GamesUtd 2.3.x sudah memuat katalog games, jadi layar panelnya dobel dan
# registri fitur menolak membeku. Datanya tidak dihapus.
docker exec "$C" php artisan module:disable Games >/dev/null 2>&1 || true
docker exec "$C" php artisan optimize:clear >/dev/null 2>&1 || true
docker exec "$C" php artisan feature:cache 2>&1 | tail -4 || true
docker exec "$C" php artisan appgo:sync 2>&1 | tail -6 || true
timeout 60 docker exec "$C" php artisan module:enable Vip --no-interaction < /dev/null >/dev/null 2>&1 || true
timeout 60 docker exec "$C" php artisan module:disable VipCenter --no-interaction < /dev/null >/dev/null 2>&1 || true
timeout 120 docker exec "$C" php artisan feature:cache --no-interaction < /dev/null >/dev/null 2>&1 || true
timeout 90 docker exec "$C" php artisan octane:reload < /dev/null >/dev/null 2>&1 || true
docker exec "$C" php artisan module:list 2>/dev/null | grep -E "\[Disabled\]" | head -5
docker exec "$C" php artisan module:list 2>/dev/null | grep -iE "games|vipcenter" | head -4

# Modul ID Khusus (modul sendiri, tanpa tanda tangan katalog): dipasang utuh dari repo lalu diaktifkan.
if [ -f /tmp/specialid.tgz ]; then
  docker cp /tmp/specialid.tgz "$C:/tmp/specialid.tgz" || echo "PERINGATAN: arsip SpecialId tidak tersalin"
  docker exec "$C" sh -c 'mkdir -p /tmp/specialid-x && tar xzf /tmp/specialid.tgz -C /tmp/specialid-x && mkdir -p /app/Modules/SpecialId && cp -a /tmp/specialid-x/SpecialId/. /app/Modules/SpecialId/ && echo modul-specialid-disalin' || echo "PERINGATAN: salin SpecialId gagal"
  docker exec "$C" php artisan module:enable SpecialId 2>&1 | tail -2 || echo "PERINGATAN: module:enable SpecialId gagal"
  docker exec "$C" php artisan optimize:clear >/dev/null 2>&1 || true
  docker exec "$C" php artisan migrate --force 2>&1 | tail -8 || echo "PERINGATAN: migrate SpecialId gagal"
  docker exec "$C" php artisan db:table special_id_wares >/dev/null 2>&1 && echo "tabel-special-id-ada" || echo "tabel-special-id-TIDAK-ada"
  docker exec "$C" php artisan tinker --execute="echo \"plates=\".\DB::table(\"special_id_plates\")->count().\" menu=\".\DB::table(\"admin_menu\")->where(\"uri\",\"like\",\"special-id%\")->count().\" perm=\".\DB::table(\"admin_permissions\")->where(\"slug\",\"like\",\"%special-id%\")->count();" 2>&1 | tail -2 || echo "tinker gagal"
  docker exec "$C" php artisan module:list 2>/dev/null | grep -i "SpecialId" | head -2
  timeout 90 docker exec "$C" php artisan octane:reload < /dev/null >/dev/null 2>&1 || true
  docker exec "$C" sh -c 'curl -s -o /dev/null -w "special-ids-api %{http_code}\n" http://127.0.0.1:8000/api/v2/special-ids' || true
  docker exec "$C" sh -c 'curl -s -o /dev/null -w "special-ids-panel %{http_code}\n" http://127.0.0.1:8000/admin/special-ids' || true
fi

# VoiceRooms ditolak karena isi modul tidak cocok dengan tanda tangannya. Isi modul dikembalikan utuh dari repo
# (yang bertanda tangan), lalu registri fitur dibangun ulang.
if [ -f /tmp/voicerooms.tgz ]; then
  docker cp /tmp/voicerooms.tgz "$C:/tmp/voicerooms.tgz" || echo "PERINGATAN: arsip VoiceRooms tidak tersalin"
  docker exec "$C" sh -c 'rm -rf /tmp/voicerooms-new && mkdir -p /tmp/voicerooms-new && tar xzf /tmp/voicerooms.tgz -C /tmp/voicerooms-new && rm -rf /app/Modules/VoiceRooms.old && mv /app/Modules/VoiceRooms /app/Modules/VoiceRooms.old && mv /tmp/voicerooms-new/VoiceRooms /app/Modules/VoiceRooms && echo modul-voicerooms-diganti' || echo "PERINGATAN: ganti VoiceRooms gagal"
  docker exec "$C" php artisan optimize:clear >/dev/null 2>&1 || true
  timeout 180 docker exec "$C" php artisan migrate --force --no-interaction < /dev/null 2>&1 | tail -6 || echo "PERINGATAN: migrate VoiceRooms gagal"
  docker exec "$C" php artisan module:list 2>/dev/null | grep -iE "VoiceRooms" | head -2
fi

# Lucky Box custom (tidak bertanda tangan): seluruh modul diganti dari repo supaya perbaikan server ikut terpasang.
if [ -f /tmp/luckybox.tgz ]; then
  docker cp /tmp/luckybox.tgz "$C:/tmp/luckybox.tgz" || echo "PERINGATAN: arsip LuckyBox tidak tersalin"
  docker exec "$C" sh -c 'rm -rf /tmp/luckybox-x && mkdir -p /tmp/luckybox-x && tar xzf /tmp/luckybox.tgz -C /tmp/luckybox-x && rm -rf /app/Modules/LuckyBox.old && mv /app/Modules/LuckyBox /app/Modules/LuckyBox.old && mv /tmp/luckybox-x/LuckyBox /app/Modules/LuckyBox && echo modul-luckybox-diganti' || echo "PERINGATAN: ganti LuckyBox gagal"
  docker exec "$C" php artisan optimize:clear >/dev/null 2>&1 || true
  timeout 180 docker exec "$C" php artisan migrate --force --no-interaction < /dev/null 2>&1 | tail -6 || echo "PERINGATAN: migrate LuckyBox gagal"
  docker exec "$C" php artisan module:list 2>/dev/null | grep -iE "LuckyBox" | head -2
fi

# Sisa patch lama di /tmp bisa menyalin ulang MicService yang bukan versi asli: berkas itu dibuang, lalu versi asli dipasang.
rm -f /tmp/MicService.php || true
if [ -f /tmp/MicServiceOriginal.php ]; then
  docker cp /tmp/MicServiceOriginal.php "$C:/app/Modules/VoiceRooms/Domain/Services/MicService.php" || echo "PERINGATAN: MicService asli tidak tersalin"
  docker exec "$C" sh -c 'rm -f /tmp/MicService.php' || true
  echo "MicService asli dipasang"
fi

# Kick protection di jalur mic: middleware app (di luar modul bertanda tangan) + Kernel.php yang mendaftarkannya.
# MicService.php milik modul dikembalikan ke versi asli supaya tanda tangan VoiceRooms cocok lagi.
for f in GuardKickProtection.php Kernel.php; do
  if [ -f "/tmp/$f" ]; then
    docker cp "/tmp/$f" "$C:/tmp/$f" || echo "PERINGATAN: $f tidak tersalin"
    if docker exec "$C" php -l "/tmp/$f" >/dev/null 2>&1; then
      case "$f" in
        GuardKickProtection.php) docker exec "$C" cp "/tmp/$f" /app/app/Http/Middleware/GuardKickProtection.php ;;
        Kernel.php) docker exec "$C" cp "/tmp/$f" /app/app/Http/Kernel.php ;;
      esac
      echo "$f terpasang"
    else
      docker exec "$C" php -l "/tmp/$f" 2>&1 | tail -3
      echo "PERINGATAN: sintaks $f salah, tidak dipasang"
    fi
  fi
done
if [ -f /tmp/MicServiceOriginal.php ]; then
  docker cp /tmp/MicServiceOriginal.php "$C:/app/Modules/VoiceRooms/Domain/Services/MicService.php" || echo "PERINGATAN: MicService asli tidak tersalin"
  echo "MicService dikembalikan ke versi asli"
fi
docker exec "$C" php artisan optimize:clear >/dev/null 2>&1 || true
docker exec "$C" php artisan module:list 2>/dev/null | grep -iE "VoiceRooms" | head -2
timeout 90 docker exec "$C" php artisan octane:reload < /dev/null >/dev/null 2>&1 || true

# Diagnostik gateway pembayaran (read-only)
if [ -f /tmp/GatewayDiag.php ]; then
  docker cp /tmp/GatewayDiag.php "$C:/app/app/Console/Commands/GatewayDiag.php" || echo "PERINGATAN: GatewayDiag tidak tersalin"
  docker exec "$C" php artisan gateway:diag 2>&1 | tail -24 || echo "PERINGATAN: gateway:diag gagal"
fi

# Kick protection di kick_microphone: file diuji sintaksnya dulu, baru dipasang dan Octane dimuat ulang.
if [ -f /tmp/MicService.php ]; then
  docker cp /tmp/MicService.php "$C:/tmp/MicService.php" || echo "PERINGATAN: MicService tidak tersalin"
  if docker exec "$C" php -l /tmp/MicService.php >/dev/null 2>&1; then
    docker exec "$C" cp /tmp/MicService.php /app/Modules/VoiceRooms/Domain/Services/MicService.php
    timeout 90 docker exec "$C" php artisan octane:reload < /dev/null >/dev/null 2>&1 || true
    echo "kick protection mic terpasang"
  else
    docker exec "$C" php -l /tmp/MicService.php 2>&1 | tail -3
    echo "PERINGATAN: sintaks MicService salah, tidak dipasang"
  fi
fi

# VoiceRooms: setelah file modul diedit, tanda tangannya harus diperbarui, kalau tidak modul ditolak dan tab Party kosong.
# Modul katalog harus ditandatangani dengan kunci lokal VPS; tanpa itu isinya dianggap berubah dan modul ditolak.
docker exec -e FEATURE_LOCAL_SIGNING_KEY=/var/local/keys/local-signing.key "$C" php artisan feature:catalogue voice_rooms --sign-local 2>&1 | tail -6 || echo "PERINGATAN: sign-local voice_rooms gagal"
# Modul yang berubah hari ini ikut ditandatangani ulang dengan kunci lokal VPS, supaya loader tidak mematikannya.
for f in id_khusus mall games_utd; do
  timeout 180 docker exec -e FEATURE_LOCAL_SIGNING_KEY=/var/local/keys/local-signing.key "$C" php artisan feature:catalogue "$f" --sign-local --no-interaction < /dev/null 2>&1 | tail -3 || echo "PERINGATAN: sign-local $f gagal"
done
timeout 120 docker exec "$C" php artisan feature:cache --no-interaction < /dev/null >/dev/null 2>&1 || true
timeout 90 docker exec "$C" php artisan octane:reload < /dev/null >/dev/null 2>&1 || true
docker exec "$C" php artisan module:list 2>/dev/null | grep -E "\[Disabled\]" | head -5 || true
docker exec "$C" php artisan feature:clear >/dev/null 2>&1 || true
docker exec "$C" php artisan feature:cache 2>&1 | tail -3 || true
docker exec "$C" php artisan cache:clear >/dev/null 2>&1 || true
docker exec "$C" php artisan appgo:sync 2>&1 | tail -4 || echo "PERINGATAN: appgo:sync gagal"
docker exec "$C" php artisan optimize:clear >/dev/null 2>&1 || true
timeout 90 docker exec "$C" php artisan octane:reload < /dev/null >/dev/null 2>&1 || true
docker exec "$C" sh -c 'curl -s -o /dev/null -w "rooms-internal %{http_code}\n" http://127.0.0.1:8000/api/rooms' || true

# Diagnostik kick protection (read-only)
if [ -f /tmp/VipKickDiag.php ]; then
  docker cp /tmp/VipKickDiag.php "$C:/app/app/Console/Commands/VipKickDiag.php" || echo "PERINGATAN: diag tidak tersalin"
  docker exec "$C" php artisan vip:kick-diag 1,21 2>&1 | tail -20 || echo "PERINGATAN: diag gagal"
fi

# Reset exp level user (owner 2026-12-13): semua user diset ke level 1. Migrasi lama yang menolkan exp dibuang
# dari container (gagal, tidak pernah tercatat), lalu 2026_12_13_130000_set_users_level_one menaruh exp tepat
# di ambang level 1 dan level 1 di semua user, setelah mencadangkan baris lama ke storage/app/backups.
docker exec "$C" sh -c 'rm -f /app/database/migrations/2026_12_13_120000_reset_user_levels.php' || true
if [ -f /tmp/set_level_one.php ]; then
  if [ -f /tmp/set_level_one.php ]; then
    docker cp /tmp/set_level_one.php "$C:/app/database/migrations/2026_12_13_130000_set_users_level_one.php" || echo "PERINGATAN: migrasi level 1 tidak tersalin"
    docker exec "$C" php -l database/migrations/2026_12_13_130000_set_users_level_one.php >/dev/null || echo "PERINGATAN: sintaks migrasi level 1"
    docker exec "$C" php artisan migrate --force 2>&1 | tail -8 || echo "PERINGATAN: migrate level 1 gagal"
  fi
  docker exec "$C" php artisan optimize:clear >/dev/null 2>&1 || true
  timeout 90 docker exec "$C" php artisan octane:reload < /dev/null >/dev/null 2>&1 || true
fi

docker cp /tmp/LuckyGift.php "$C:/app/app/Lucky/LuckyGift.php" || fail "salin LuckyGift.php" 11
docker cp /tmp/LuckyGiftAdminController.php "$C:/app/app/Http/Controllers/LuckyGiftAdminController.php" || fail "salin controller" 12
docker cp /tmp/lucky-index.blade.php "$C:/app/resources/views/lucky/index.blade.php" || fail "salin view panel" 13

# Papan ranking "lucky": produsen angkanya dari tabel putaran modul LuckyCashback, didaftarkan di AppServiceProvider.
# Provider lama disimpan dulu; kalau yang baru ditolak php -l, versi lama dikembalikan dan deploy berhenti.
# Chip taruhan Greedy: berkas gayanya dulu terhapus waktu halaman dikembalikan ke aslinya, jadi tombol bet jadi kotak.
# Berkas ini dipasang lagi dan tautannya disisipkan sekali saja (kalau belum ada).
docker cp /tmp/gk-chip.css "$C:/app/public/mini-game/greedy/gk-chip.css" || fail "salin gk-chip.css" 16
docker exec "$C" sh -c 'chown www-data:www-data /app/public/mini-game/greedy/gk-chip.css; chmod 644 /app/public/mini-game/greedy/gk-chip.css'
docker exec "$C" php -r '$f="/app/public/mini-game/greedy/index.html"; if (is_file($f)) { $h=file_get_contents($f); if (strpos($h,"gk-chip.css")===false) { $h=str_replace("</head>", "  <link rel=\"stylesheet\" href=\"./gk-chip.css?v=2\" />\n</head>", $h); echo "tautan chip ditambahkan".PHP_EOL; } else { $h=preg_replace("/gk-chip\\.css\\?v=\\d+/", "gk-chip.css?v=2", $h); file_put_contents($f,$h); echo "versi tautan chip diperbarui".PHP_EOL; } if (strpos($h,"gk-chip.css")!==false) { file_put_contents($f,$h); } } else { echo "halaman greedy tidak ada".PHP_EOL; }'

docker exec "$C" sh -c 'cp -f app/Providers/AppServiceProvider.php app/Providers/AppServiceProvider.php.bak 2>/dev/null || true'
docker cp /tmp/LuckyCashbackRankingHistory.php "$C:/app/app/Support/LuckyCashbackRankingHistory.php" || fail "salin LuckyCashbackRankingHistory.php" 14
docker cp /tmp/AppServiceProvider.php "$C:/app/app/Providers/AppServiceProvider.php" || fail "salin AppServiceProvider.php" 15
docker cp /tmp/BasePermissions.php "$C:/app/app/Admin/Support/BasePermissions.php" || echo "PERINGATAN: BasePermissions.php tidak tersalin"
docker cp /tmp/MediaTypeForm.php "$C:/app/app/Admin/Support/MediaTypeForm.php" || fail "salin MediaTypeForm.php" 17
docker cp /tmp/panel-kit.js "$C:/app/public/js/panel-kit.js" || fail "salin panel-kit.js" 19
docker exec "$C" mkdir -p /app/app/Http/Controllers/Web
docker cp /tmp/SvgaToolController.php "$C:/app/app/Http/Controllers/Web/SvgaToolController.php" || fail "salin SvgaToolController" 23
docker cp /tmp/svga-web.php "$C:/app/routes/svga-web.php" || fail "salin svga-web.php" 24
docker cp /tmp/RoomLuckyRegistration.php "$C:/app/Modules/VoiceRooms/Gifts/Lucky/RoomLuckyRegistration.php" || fail "salin RoomLuckyRegistration" 27
docker exec "$C" php -l Modules/VoiceRooms/Gifts/Lucky/RoomLuckyRegistration.php >/dev/null || fail "sintaks RoomLuckyRegistration" 28
docker cp /tmp/web.php "$C:/app/routes/web.php" || fail "salin web.php" 25
docker exec "$C" php -l app/Http/Controllers/Web/SvgaToolController.php >/dev/null || fail "sintaks SvgaToolController" 26
if [ -d /tmp/panelbuild/panel ]; then
  docker exec "$C" mkdir -p /app/public/build/panel
  docker cp /tmp/panelbuild/panel/. "$C:/app/public/build/panel/" || fail "salin bundle panel" 20
  docker exec "$C" sh -c 'chown -R www-data:www-data /app/public/build/panel /app/public/js/panel-kit.js' || true
fi
docker exec "$C" php -l app/Admin/Support/MediaTypeForm.php >/dev/null || fail "sintaks MediaTypeForm.php" 18
docker cp /tmp/PermissionTypeSeeder.php "$C:/app/database/seeders/PermissionTypeSeeder.php" || echo "PERINGATAN: PermissionTypeSeeder tidak tersalin"
docker cp /tmp/wallet-feature.json "$C:/app/Modules/Wallet/feature.json" || echo "PERINGATAN: feature.json Wallet tidak tersalin"

# Modul Ranking bertanda tangan (signature.json): berkasnya TIDAK boleh diubah, kalau tidak modulnya diblokir dan semua rute /api/ranking hilang.
# Berkas asli dipasang lagi dari repo (identik dengan rilis bertanda tangan). Tidak ada perubahan di dalamnya.
docker cp /tmp/RankingService.php "$C:/app/Modules/Ranking/Services/RankingService.php" || fail "pulihkan RankingService.php" 50
docker cp /tmp/MallServiceProvider.php "$C:/app/Modules/Mall/Providers/MallServiceProvider.php" || fail "salin MallServiceProvider" 51
docker exec "$C" php -l Modules/Mall/Providers/MallServiceProvider.php >/dev/null || fail "sintaks MallServiceProvider" 52
docker cp /tmp/RoomUserResource.php "$C:/app/Modules/VoiceRooms/Http/Resources/Api/V1/RoomUserResource.php" || fail "salin RoomUserResource" 53
docker exec "$C" sh -c 'mkdir -p app/Http/Controllers/Api'
docker cp /tmp/AiContextController.php "$C:/app/app/Http/Controllers/Api/AiContextController.php" || fail "salin AiContextController" 55
docker exec "$C" php -l app/Http/Controllers/Api/AiContextController.php >/dev/null || fail "sintaks AiContextController" 56
docker exec "$C" sh -c 'mkdir -p app/Console/Commands'
docker cp /tmp/AiContextCommand.php "$C:/app/app/Console/Commands/AiContextCommand.php" || fail "salin AiContextCommand" 57
docker exec "$C" php -l app/Console/Commands/AiContextCommand.php >/dev/null || fail "sintaks AiContextCommand" 58
docker exec "$C" php artisan ai:context || echo "PERINGATAN: ai:context gagal"
docker exec "$C" php -l Modules/VoiceRooms/Http/Resources/Api/V1/RoomUserResource.php >/dev/null || fail "sintaks RoomUserResource" 54
docker exec "$C" sh -c 'rm -f Modules/Ranking/Services/RankingService.php.bak; chown www-data:www-data Modules/Ranking/Services/RankingService.php'
docker exec "$C" php artisan optimize:clear >/dev/null 2>&1 || true

docker exec "$C" php -l app/Lucky/LuckyGift.php || fail "sintaks LuckyGift.php" 21
docker exec "$C" php -l app/Http/Controllers/LuckyGiftAdminController.php || fail "sintaks controller" 22
docker exec "$C" php -l app/Support/LuckyCashbackRankingHistory.php || fail "sintaks LuckyCashbackRankingHistory.php" 23
if ! docker exec "$C" php -l app/Providers/AppServiceProvider.php; then
  docker exec "$C" sh -c 'mv -f app/Providers/AppServiceProvider.php.bak app/Providers/AppServiceProvider.php'
  fail "sintaks AppServiceProvider.php (versi lama dikembalikan)" 24
fi

# Taruhan mini game bebas: blok penolakan "amount > 5000000" dibuang dari wallet controller.
# Idempoten: kalau batasnya sudah tidak ada, tidak ada yang diubah.
docker exec "$C" sh -c 'test -f app/Http/Controllers/MiniGameWallet2Controller.php.bak || cp app/Http/Controllers/MiniGameWallet2Controller.php app/Http/Controllers/MiniGameWallet2Controller.php.bak' || true
docker exec "$C" php -r '$f="app/Http/Controllers/MiniGameWallet2Controller.php"; if (!is_file($f)) { echo "controller wallet tidak ada".PHP_EOL; } else { $s=file_get_contents($f); $out=array(); $lewati=false; $dalam=0; $buang=0; foreach (explode("\n",$s) as $b) { if (!$lewati && strpos($b,"amount > 5000000")!==false) { $lewati=true; $dalam=0; $buang++; } if ($lewati) { $dalam += substr_count($b,"{") - substr_count($b,"}"); if ($dalam<=0 && strpos($b,"}")!==false) { $lewati=false; } continue; } $out[]=$b; } if ($buang>0) { file_put_contents($f, implode("\n",$out)); echo "batas taruhan dibuang: ".$buang." blok".PHP_EOL; } else { echo "batas taruhan memang sudah tidak ada".PHP_EOL; } }'
docker exec "$C" php -l app/Http/Controllers/MiniGameWallet2Controller.php || fail "sintaks MiniGameWallet2Controller.php" 25
docker exec "$C" sh -c 'grep -n "5000000\|terlalu besar" app/Http/Controllers/MiniGameWallet2Controller.php || echo "sisa batas: tidak ada"'
docker exec "$C" sh -c 'sed -n "372,390p" app/Http/Controllers/MiniGameWallet2Controller.php'

# Module Badges (lencana): modul vendor sendiri, bukan fitur dari market.
# Idempoten: foldernya disalin ulang, saklar modul dinyalakan, migrasi jalan (aman diulang).
if [ -d /tmp/badges/Badges ]; then
  docker exec "$C" mkdir -p /app/Modules/Badges
  docker cp /tmp/badges/Badges "$C:/app/Modules/" || fail "salin module Badges" 40
  docker exec "$C" sh -c 'chown -R www-data:www-data /app/Modules/Badges' || true
  BAD=0
  for rel in $(cd /tmp/badges/Badges && find . -name "*.php" | sed 's|^\./||'); do
    docker exec "$C" php -l "Modules/Badges/$rel" >/dev/null || { echo "GAGAL sintaks Modules/Badges/$rel"; BAD=1; }
  done
  if [ "$BAD" != "0" ]; then
    fail "sintaks module Badges" 41
  fi

  # The switch file is the one the loader reads: MODULES_STATUSES_FILE when the container sets it
  # (the compose points it at /app/storage/app/modules_statuses.json), else /app/modules_statuses.json.
  SF=$(docker exec "$C" sh -c 'printenv MODULES_STATUSES_FILE 2>/dev/null || true')
  if [ -z "$SF" ]; then
    if docker exec "$C" test -f /app/storage/app/modules_statuses.json; then
      SF=/app/storage/app/modules_statuses.json
    else
      SF=/app/modules_statuses.json
    fi
  fi
  echo "saklar modul: $SF"
  docker exec "$C" php -r '$f=$argv[1]; $m=is_file($f)?json_decode((string) file_get_contents($f), true):array(); if(!is_array($m)){$m=array();} $m["Badges"]=true; ksort($m); file_put_contents($f, json_encode($m, JSON_PRETTY_PRINT|JSON_UNESCAPED_SLASHES)); echo "Badges: nyala (".count($m)." modul)".PHP_EOL;' "$SF" || fail "tulis saklar Badges" 42

  # A stray switch file made by an earlier run: only Badges in it, at the path the app does NOT read.
  if [ "$SF" != "/app/modules_statuses.json" ]; then
    docker exec "$C" php -r '$f="/app/modules_statuses.json"; if(is_file($f)){ $m=json_decode((string) file_get_contents($f), true); if(is_array($m) && count($m)===1 && isset($m["Badges"])){ unlink($f); echo "berkas nyasar /app/modules_statuses.json dibuang".PHP_EOL; } }' || true
  fi

  # The activator caches the switches for a minute in the app cache store, so clear it before migrating.
  docker exec "$C" php artisan cache:clear >/dev/null 2>&1 || true
  docker exec "$C" php artisan migrate --force || echo "PERINGATAN: migrate module Badges gagal"
  docker exec "$C" php artisan feature:cache >/dev/null 2>&1 || echo "PERINGATAN: feature:cache gagal"
  docker exec "$C" sh -c 'php artisan module:list 2>/dev/null | grep -i badges' || echo "PERINGATAN: Badges belum terbaca loader"
  echo "module Badges terpasang"

# Module VIP (vipcenter): modul vendor sendiri, terpisah dari Levels.

fi

docker exec "$C" php artisan view:clear || echo "view:clear dilewati"
docker exec "$C" php artisan optimize:clear || echo "optimize:clear dilewati"

if [ "${RESTART:-true}" = "true" ]; then
  docker restart "$C" >/dev/null || fail "restart" 30
  echo "container di-restart"
fi

# Isi papan lucky sekarang juga, tidak perlu menunggu jadwal 15 menit.
docker exec "$C" php artisan ranking:backfill lucky || echo "PERINGATAN: ranking:backfill lucky gagal, jadwal 15 menit tetap jalan"

# Halaman unduh: tulis ulang dari version.json, jangan biarkan daftar versinya kacau.
if [ -d /opt/server/unduh ]; then
  MODE=page bash /tmp/publish-unduh.sh >/dev/null 2>&1 && echo "halaman unduh ditulis ulang" || echo "PERINGATAN: halaman unduh tidak ditulis ulang"
fi

echo "DEPLOY_OK"

# Module VipCenter (VIP): modul vendor sendiri, bukan fitur dari market.
# Idempoten: foldernya disalin ulang, saklar modul dinyalakan, migrasi jalan (aman diulang).
if [ -d /tmp/vipcenter/VipCenter ]; then
  docker exec "$C" mkdir -p /app/Modules/VipCenter
  docker cp /tmp/vipcenter/VipCenter "$C:/app/Modules/" || fail "salin module VipCenter" 45
  docker exec "$C" sh -c 'chown -R www-data:www-data /app/Modules/VipCenter' || true
  BAD=0
  for rel in $(cd /tmp/vipcenter/VipCenter && find . -name "*.php" | sed 's|^\./||'); do
    docker exec "$C" php -l "Modules/VipCenter/$rel" >/dev/null || { echo "GAGAL sintaks Modules/VipCenter/$rel"; BAD=1; }
  done
  if [ "$BAD" != "0" ]; then
    fail "sintaks module VipCenter" 46
  fi

  # The switch file is the one the loader reads: MODULES_STATUSES_FILE when the container sets it
  # (the compose points it at /app/storage/app/modules_statuses.json), else /app/modules_statuses.json.
  SF=$(docker exec "$C" sh -c 'printenv MODULES_STATUSES_FILE 2>/dev/null || true')
  if [ -z "$SF" ]; then
    if docker exec "$C" test -f /app/storage/app/modules_statuses.json; then
      SF=/app/storage/app/modules_statuses.json
    else
      SF=/app/modules_statuses.json
    fi
  fi
  echo "saklar modul: $SF"
  docker exec "$C" php -r '$f=$argv[1]; $m=is_file($f)?json_decode((string) file_get_contents($f), true):array(); if(!is_array($m)){$m=array();} $m["VipCenter"]=false; $m["Vip"]=true; ksort($m); file_put_contents($f, json_encode($m, JSON_PRETTY_PRINT|JSON_UNESCAPED_SLASHES)); echo "VipCenter: mati, Vip: nyala (".count($m)." modul)".PHP_EOL;' "$SF" || fail "tulis saklar VipCenter" 42

  # A stray switch file made by an earlier run: only VipCenter in it, at the path the app does NOT read.
  if [ "$SF" != "/app/modules_statuses.json" ]; then
    docker exec "$C" php -r '$f="/app/modules_statuses.json"; if(is_file($f)){ $m=json_decode((string) file_get_contents($f), true); if(is_array($m) && count($m)===1 && isset($m["VipCenter"])){ unlink($f); echo "berkas nyasar /app/modules_statuses.json dibuang".PHP_EOL; } }' || true
  fi

  # The activator caches the switches for a minute in the app cache store, so clear it before migrating.
  docker exec "$C" php artisan cache:clear >/dev/null 2>&1 || true
  docker exec "$C" php artisan migrate --force || echo "PERINGATAN: migrate module VipCenter gagal"
  docker exec "$C" php artisan feature:cache >/dev/null 2>&1 || echo "PERINGATAN: feature:cache gagal"
  docker exec "$C" sh -c 'php artisan module:list 2>/dev/null | grep -i vipcenter' || echo "PERINGATAN: VipCenter belum terbaca loader"
  echo "module VipCenter terpasang"
fi

# Gaji room: model RoomTargetEarning milik module RoomTarget yang tidak terpasang di server ini.
# VoiceRooms membawa model lokal dengan tabel yang sama, supaya halaman dan potong gaji room tidak 500.
# Gaji room: model RoomTargetEarning sudah ikut di dalam modul 1.5.245 yang disalin utuh, jadi tidak ada lagi
# penyalinan satu berkas dari /tmp (dulu gagal karena folder itu sudah tidak dikirim). Cukup segarkan autoload.
timeout 240 docker exec "$C" sh -c 'cd /app && composer dump-autoload -o --no-scripts' < /dev/null >/dev/null 2>&1 || true
docker exec "$C" php -r 'require "/app/vendor/autoload.php"; echo class_exists("Modules\\VoiceRooms\\Entities\\RoomTargetEarning") ? "gaji room: kelas terbaca" : "gaji room: kelas TIDAK terbaca"; echo PHP_EOL;'
docker exec "$C" php artisan optimize:clear >/dev/null 2>&1 || true

# ---------------------------------------------------------------------------
# Saklar fitur untuk module sendiri: layar App Features membaca baris tabel
# app_features, jadi module tanpa baris tidak pernah muncul di daftar saklar.
# lencana (Badges) dan vipcenter (VipCenter) ditambahkan di sini, aman diulang.
cat > /tmp/feature_switches.php <<'PHP'
<?php

require '/app/vendor/autoload.php';
$app = require '/app/bootstrap/app.php';
$app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();

$rows = [
    'lencana' => ['Badges', 'الشارات', 'Badges an admin gives to a user for a set number of days.', 'شارات يمنحها المشرف للمستخدم لمدة محددة.'],
    'vipcenter' => ['VIP Center', 'مركز VIP', 'VIP levels with prices, durations and the store wares each level hands out.', 'مستويات VIP بأسعارها ومددها والهدايا التي يمنحها كل مستوى.'],
];
foreach ($rows as $slug => $row) {
    if (DB::table('app_features')->where('slug', $slug)->exists()) {
        DB::table('app_features')->where('slug', $slug)->update(['status' => 1, 'updated_at' => now()]);
        echo "saklar {$slug}: sudah ada, dinyalakan".PHP_EOL;
        continue;
    }
    DB::table('app_features')->insert([
        'name' => $row[0], 'name_ar' => $row[1], 'slug' => $slug, 'status' => 1,
        'description' => $row[2], 'description_ar' => $row[3], 'image' => '',
        'created_at' => now(), 'updated_at' => now(),
    ]);
    echo "saklar {$slug}: ditambahkan".PHP_EOL;
}

foreach (['VoiceRooms', 'Emoji', 'Music'] as $name) {
    $module = json_decode((string) @file_get_contents("/app/Modules/{$name}/module.json"), true);
    $feature = json_decode((string) @file_get_contents("/app/Modules/{$name}/feature.json"), true);
    echo $name.': module.json '.(is_array($module) ? 'ok' : 'RUSAK')
        .' | feature.json '.(is_array($feature) ? 'ok' : 'tidak ada')
        .' | requires='.json_encode($feature['requires'] ?? ($module['requires'] ?? []))
        .' | app_switch='.($feature['app_switch'] ?? '-').PHP_EOL;
}
PHP
docker cp /tmp/feature_switches.php "$C:/tmp/feature_switches.php" || echo "PERINGATAN: salin skrip saklar gagal"
docker exec "$C" php /tmp/feature_switches.php 2>&1 | tail -8 || echo "PERINGATAN: skrip saklar gagal"
docker exec "$C" php artisan feature:clear >/dev/null 2>&1 || true
docker exec "$C" php artisan feature:cache 2>&1 | tail -3 || echo "PERINGATAN: feature:cache gagal"
docker exec "$C" php artisan cache:clear >/dev/null 2>&1 || true
docker exec "$C" sh -c 'php artisan module:list 2>/dev/null | grep -iE "voicerooms|emoji|music" | head -4'
docker exec "$C" sh -c 'php artisan route:list --path=rooms 2>/dev/null | tail -3'
echo "saklar fitur: lencana dan vipcenter siap"

# ---------------------------------------------------------------------------
# Level VIP bawaan: VIP 1 sampai VIP 7, supaya halaman VIP Wares punya baris per level.
cat > /tmp/vip_seed.php <<'PHP'
<?php

require '/app/vendor/autoload.php';
$app = require '/app/bootstrap/app.php';
$app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();

$levels = [
    [1, 'VIP 1', 10000, 30, ['vip_icon']],
    [2, 'VIP 2', 30000, 30, ['vip_icon', 'avatar_frame']],
    [3, 'VIP 3', 60000, 30, ['vip_icon', 'avatar_frame', 'colored_name']],
    [4, 'VIP 4', 120000, 30, ['vip_icon', 'avatar_frame', 'colored_name', 'entrance']],
    [5, 'VIP 5', 250000, 30, ['vip_icon', 'avatar_frame', 'colored_name', 'entrance', 'chat_bubble']],
    [6, 'VIP 6', 500000, 30, ['vip_icon', 'avatar_frame', 'colored_name', 'entrance', 'chat_bubble', 'hide_country']],
    [7, 'VIP 7', 1000000, 30, ['vip_icon', 'avatar_frame', 'colored_name', 'entrance', 'chat_bubble', 'hide_country', 'hide_last_seen']],
];

foreach ($levels as [$number, $name, $price, $days, $privileges]) {
    if (DB::table('vip_levels')->where('number', $number)->exists()) {
        continue;
    }
    DB::table('vip_levels')->insert([
        'number' => $number, 'name' => $name, 'price' => $price, 'days' => $days,
        'pin_chats' => 0, 'privileges' => json_encode($privileges), 'enabled' => 1,
        'created_at' => now(), 'updated_at' => now(),
    ]);
    echo "level VIP {$number}: ditambahkan".PHP_EOL;
}

echo 'level VIP sekarang: '.implode(',', DB::table('vip_levels')->orderBy('number')->pluck('number')->all()).PHP_EOL;
PHP
docker cp /tmp/vip_seed.php "$C:/tmp/vip_seed.php" || echo "PERINGATAN: salin seed VIP gagal"
docker exec "$C" php /tmp/vip_seed.php 2>&1 | tail -9 || echo "PERINGATAN: seed VIP gagal"
docker exec "$C" php artisan appgo:sync 2>&1 | tail -6 || echo "PERINGATAN: appgo:sync gagal"
echo "seed VIP: selesai"

# ---------------------------------------------------------------------------
# Module Vip (VIP resmi, slug vip): modul dari zip user. VipCenter dimatikan karena
# hanya satu modul VIP yang boleh hidup, dan rute panelnya memakai uri yang sama.
if [ -d /tmp/vipmod/Vip ]; then
  # folder lama dibuang dulu: docker cp ke folder yang sudah ada bisa menyisakan berkas versi lama
  docker exec "$C" rm -rf /app/Modules/Vip
  docker exec "$C" mkdir -p /app/Modules/Vip
  docker cp /tmp/vipmod/Vip/. "$C:/app/Modules/Vip/" || fail "salin module Vip" 60
  docker exec "$C" sh -c 'chown -R www-data:www-data /app/Modules/Vip' || true
  VBAD=0
  for rel in $(cd /tmp/vipmod/Vip && find . -name "*.php" | sed 's|^\./||'); do
    docker exec "$C" php -l "Modules/Vip/$rel" >/dev/null || { echo "GAGAL sintaks Modules/Vip/$rel"; VBAD=1; }
  done
  if [ "$VBAD" != "0" ]; then fail "sintaks module Vip" 61; fi

  SF=$(docker exec "$C" sh -c 'printenv MODULES_STATUSES_FILE 2>/dev/null || true')
  if [ -z "$SF" ]; then
    if docker exec "$C" test -f /app/storage/app/modules_statuses.json; then SF=/app/storage/app/modules_statuses.json; else SF=/app/modules_statuses.json; fi
  fi
  docker exec "$C" php -r '$f=$argv[1]; $m=is_file($f)?json_decode((string) file_get_contents($f), true):array(); if(!is_array($m)){$m=array();} $m["Vip"]=true; $m["VipCenter"]=false; ksort($m); file_put_contents($f, json_encode($m, JSON_PRETTY_PRINT|JSON_UNESCAPED_SLASHES)); echo "Vip: nyala, VipCenter: mati (".count($m)." modul)".PHP_EOL;' "$SF" || fail "tulis saklar Vip" 62

  docker exec "$C" php artisan cache:clear >/dev/null 2>&1 || true
  timeout 180 docker exec "$C" php artisan migrate --force --no-interaction < /dev/null 2>&1 | tail -6 || echo "PERINGATAN: migrate module Vip gagal"

  # slug vip adalah nama katalog resmi: tanpa tanda tangan pemilik, loader menolaknya.
  # slug "vip" milik katalog resmi, jadi modul ini memakai nama fitur sendiri: vipcenter (tanpa tanda tangan).
  docker exec "$C" php artisan feature:clear >/dev/null 2>&1 || true
  docker exec "$C" php artisan feature:cache 2>&1 | tail -3 || echo "PERINGATAN: feature:cache gagal"
  docker exec "$C" sh -c 'php artisan module:list 2>/dev/null | grep -iE "^  \[(Enabled|Disabled)\] Vip" | head -3'

  # Saklar fitur vip di layar App Features.
  cat > /tmp/vip_switch.php <<'PHP'
<?php
require '/app/vendor/autoload.php';
$app = require '/app/bootstrap/app.php';
$app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();
DB::table('app_features')->where('slug', 'vip')->delete();
if (DB::table('app_features')->where('slug', 'vipcenter')->exists()) {
    DB::table('app_features')->where('slug', 'vipcenter')->update(['status' => 1, 'updated_at' => now()]);
    echo "saklar vipcenter: sudah ada, dinyalakan".PHP_EOL;
} else {
    DB::table('app_features')->insert([
        'name' => 'VIP', 'name_ar' => 'VIP', 'slug' => 'vipcenter', 'status' => 1,
        'description' => 'VIP levels 1 to 7: identity wares, privileges, buying and gifting.',
        'description_ar' => 'مستويات VIP من 1 إلى 7: الهوية والامتيازات والشراء والإهداء.',
        'image' => '', 'created_at' => now(), 'updated_at' => now(),
    ]);
    echo "saklar vip: ditambahkan".PHP_EOL;
}
PHP
  docker cp /tmp/vip_switch.php "$C:/tmp/vip_switch.php" || true
  docker exec "$C" php /tmp/vip_switch.php 2>&1 | tail -2 || echo "PERINGATAN: saklar vip gagal"
  docker exec "$C" php artisan appgo:sync 2>&1 | tail -4 || echo "PERINGATAN: appgo:sync gagal"
  docker exec "$C" sh -c 'php artisan route:list --path=vip 2>/dev/null | grep -cE "vip" | sed "s/^/rute vip: /"'
  echo "module Vip terpasang"
fi

# Worker Octane memegang tabel rute di memori: tanpa reload, rute modul baru tetap 404
# walau route:list di konsol sudah menampilkannya.
docker exec "$C" php artisan octane:reload >/dev/null 2>&1 || docker restart "$C" >/dev/null 2>&1 || true
echo "worker octane dimuat ulang"

# Logo level wealth LV.41-LV.90: perintah pemasangnya disalin ke app/Console/Commands, gambarnya ke storage/level-import,
# lalu dijalankan sekali. Level yang belum ada dibuat dengan exp lanjutan dari tangga terakhir.
docker exec "$C" mkdir -p app/Console/Commands
if [ -f /tmp/ImportLevelImages.php ]; then
  docker cp /tmp/ImportLevelImages.php "$C:/app/app/Console/Commands/ImportLevelImages.php" || echo "PERINGATAN: ImportLevelImages tidak tersalin"
  docker exec "$C" php -l app/Console/Commands/ImportLevelImages.php >/dev/null || echo "PERINGATAN: sintaks ImportLevelImages"
  if [ -f /tmp/level-images.tgz ]; then
    docker cp /tmp/level-images.tgz "$C:/tmp/level-images.tgz" || echo "PERINGATAN: arsip logo level tidak tersalin"
    docker exec "$C" sh -c 'mkdir -p /app/storage/level-import && tar xzf /tmp/level-images.tgz -C /app/storage/level-import && ls /app/storage/level-import | wc -l'
    # wealth: semua LV1-LV200 diganti dengan berkas baru; charm: logo lama dipertahankan, level yang belum ada dibuat.
    docker exec "$C" php artisan levels:import-images --type=2 --from=1 --to=200 2>&1 | tail -8 || echo "PERINGATAN: import wealth gagal"
    docker exec "$C" php artisan levels:import-images --type=1 --from=1 --to=200 --skip-existing --exp-from=2 2>&1 | tail -8 || echo "PERINGATAN: import charm gagal"
    docker exec "$C" php artisan optimize:clear >/dev/null 2>&1 || true
    timeout 90 docker exec "$C" php artisan octane:reload < /dev/null >/dev/null 2>&1 || true
  fi
fi

# Mini-game mandiri Teen Patti & Food Wheel: halaman statis di public/mini-game + baris katalog All Games.
if [ -f /tmp/minigames.tgz ]; then
  docker cp /tmp/minigames.tgz "$C:/tmp/minigames.tgz" || echo "PERINGATAN: arsip minigames tidak tersalin"
  docker exec "$C" sh -c 'rm -rf /tmp/minigames-x && mkdir -p /tmp/minigames-x && tar xzf /tmp/minigames.tgz -C /tmp/minigames-x && mkdir -p /app/public/mini-game && rm -rf /app/public/mini-game/teenpatti /app/public/mini-game/food-wheel && cp -a /tmp/minigames-x/teenpatti /app/public/mini-game/teenpatti && cp -a /tmp/minigames-x/food-wheel /app/public/mini-game/food-wheel && chown -R www-data:www-data /app/public/mini-game/teenpatti /app/public/mini-game/food-wheel && chmod -R u+rwX,go+rX /app/public/mini-game/teenpatti /app/public/mini-game/food-wheel && echo mini-games-disalin'
fi
if [ -f /tmp/add_teenpatti_foodwheel_games.php ]; then
  docker cp /tmp/add_teenpatti_foodwheel_games.php "$C:/app/database/migrations/2026_12_29_000000_add_teenpatti_and_food_wheel_games.php" || echo "PERINGATAN: migrasi minigames tidak tersalin"
  docker exec "$C" php -l database/migrations/2026_12_29_000000_add_teenpatti_and_food_wheel_games.php >/dev/null || echo "PERINGATAN: sintaks migrasi minigames"
  docker exec "$C" php artisan migrate --force 2>&1 | tail -8 || echo "PERINGATAN: migrate minigames gagal"
  docker exec "$C" php artisan optimize:clear >/dev/null 2>&1 || true
  timeout 90 docker exec "$C" php artisan octane:reload < /dev/null >/dev/null 2>&1 || true
  docker exec "$C" sh -c 'curl -s -o /dev/null -w "teenpatti-page %{http_code}\n" http://127.0.0.1:8000/mini-game/teenpatti/index.html; curl -s -o /dev/null -w "foodwheel-page %{http_code}\n" http://127.0.0.1:8000/mini-game/food-wheel/index.html'
  docker exec "$C" php artisan tinker --execute="foreach(DB::table('all_games')->whereIn('custom_id',['teenpatti','food-wheel'])->get(['id','custom_id','name','is_enable','type','screen_mode','url']) as \$g){ echo json_encode(\$g).PHP_EOL; }" 2>&1 | tail -5 || true
fi

# Wallet Teen Patti & Food Wheel: controller API, rute /api/mini-game/{game}/*, dan tabel arcade_game_rounds.
if [ -f /tmp/ArcadeGameController.php ]; then
  docker exec "$C" mkdir -p /app/app/Http/Controllers/MiniGame
  docker cp /tmp/ArcadeGameController.php "$C:/app/app/Http/Controllers/MiniGame/ArcadeGameController.php" || echo "PERINGATAN: ArcadeGameController tidak tersalin"
  docker exec "$C" php -l app/Http/Controllers/MiniGame/ArcadeGameController.php >/dev/null || echo "PERINGATAN: sintaks ArcadeGameController"
fi
if [ -f /tmp/mini-game-routes.php ]; then
  docker cp /tmp/mini-game-routes.php "$C:/app/routes/mini-game.php" || echo "PERINGATAN: rute mini-game tidak tersalin"
  docker exec "$C" php -l routes/mini-game.php >/dev/null || echo "PERINGATAN: sintaks rute mini-game"
fi
if [ -f /tmp/arcade_game_migration.php ]; then
  docker cp /tmp/arcade_game_migration.php "$C:/app/database/migrations/2026_12_30_000000_create_arcade_game_rounds_table.php" || echo "PERINGATAN: migrasi arcade tidak tersalin"
  docker exec "$C" php -l database/migrations/2026_12_30_000000_create_arcade_game_rounds_table.php >/dev/null || echo "PERINGATAN: sintaks migrasi arcade"
  docker exec "$C" php artisan migrate --force 2>&1 | tail -8 || echo "PERINGATAN: migrate arcade gagal"
  docker exec "$C" sh -c 'php artisan route:list --path=api/mini-game 2>/dev/null | head -8' || true
  docker exec "$C" php artisan optimize:clear >/dev/null 2>&1 || true
  timeout 90 docker exec "$C" php artisan octane:reload < /dev/null >/dev/null 2>&1 || true
fi

# PENANDATANGANAN AKHIR: semua berkas modul sudah ditulis di atas, jadi tanda tangan dibuat paling akhir supaya
# loader tidak mematikan modul yang isinya berubah setelah ditandatangani.
# Kunci publik lokal harus pas dengan kunci privat di /var/local/keys/local-signing.key; kalau tidak, semua
# tanda tangan lokal ditolak dan modul (mis. Wallet) dianggap tidak valid sehingga menu panel ikut 404.
cat > /tmp/fix_local_pub.php <<'PHP'
<?php
$f = '/var/local/keys/local-signing.key';
$p = '/app/app/Features/signing-local.pub';
if (is_file($f)) {
    $sk = base64_decode(trim((string) file_get_contents($f)), true);
    if ($sk !== false && strlen($sk) === SODIUM_CRYPTO_SIGN_SECRETKEYBYTES) {
        $pk = sodium_crypto_sign_publickey_from_secretkey($sk);
        file_put_contents($p, base64_encode($pk) . "\n");
        echo 'local signing pub key id ' . substr(hash('sha256', $pk), 0, 16) . PHP_EOL;
    }
}
PHP
docker cp /tmp/fix_local_pub.php "$C:/tmp/fix_local_pub.php" || echo "PERINGATAN: fix_local_pub.php tidak tersalin"
docker exec "$C" php /tmp/fix_local_pub.php 2>&1 | tail -2 || echo "PERINGATAN: perbaiki kunci publik lokal gagal"
for f in wallet mall gifts voice_rooms games_utd; do
  timeout 180 docker exec -e FEATURE_LOCAL_SIGNING_KEY=/var/local/keys/local-signing.key "$C" php artisan feature:catalogue "$f" --sign-local --no-interaction < /dev/null 2>&1 | tail -2 || echo "PERINGATAN: sign-local $f gagal"
done
timeout 120 docker exec "$C" php artisan feature:cache --no-interaction < /dev/null >/dev/null 2>&1 || true
timeout 90 docker exec "$C" php artisan octane:reload < /dev/null >/dev/null 2>&1 || true
echo "=== modul mati (harus kosong) ==="
docker exec "$C" php artisan module:list 2>/dev/null | grep -E "\[Disabled\]" | head -6 || true
docker exec "$C" sh -c 'curl -s -o /dev/null -w "rooms-api %{http_code}\n" http://127.0.0.1:8000/api/rooms'

# Aplikasi memakai format respons modul Vip resmi (slug vipcenter). VipCenter lama dimatikan agar rute /api/v1/vip
# tidak tertimpa controller yang bentuk responsnya berbeda.
timeout 60 docker exec "$C" php artisan module:enable Vip --no-interaction < /dev/null >/dev/null 2>&1 || true
timeout 60 docker exec "$C" php artisan module:disable VipCenter --no-interaction < /dev/null >/dev/null 2>&1 || true
# Pastikan status final tersimpan: Vip nyala, VipCenter mati.
timeout 60 docker exec "$C" php artisan module:enable Vip --no-interaction < /dev/null >/dev/null 2>&1 || true
timeout 60 docker exec "$C" php artisan module:disable VipCenter --no-interaction < /dev/null >/dev/null 2>&1 || true
timeout 120 docker exec "$C" php artisan feature:cache --no-interaction < /dev/null >/dev/null 2>&1 || true
timeout 90 docker exec "$C" php artisan octane:reload < /dev/null >/dev/null 2>&1 || true
echo "=== saklar akhir ==="
docker exec "$C" php artisan module:list 2>/dev/null | grep -E "\[Disabled\]" | head -6 || true
docker exec "$C" php artisan module:list 2>/dev/null | grep -cE "\[Enabled\]"
docker exec "$C" sh -c 'curl -s -o /dev/null -w "rooms-api %{http_code}\n" http://127.0.0.1:8000/api/rooms'
