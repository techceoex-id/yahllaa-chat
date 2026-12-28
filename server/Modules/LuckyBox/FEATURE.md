# Lucky Box (modul vendor sendiri)

Kotak koin Normal dan Super untuk arena dan voice room. Slug `luckybox`, switch aplikasi `luckybox`, folder `Modules/LuckyBox`.

## Cara kerja

- **Kotak Normal**: pengirim memilih jenis kotak dan jumlah penangkap, koin dipotong lewat Wallet (`UserCoinLogType::LUCK_BOX`).
  Sebelum dikirim, bagian tiap penangkap diacak adil: minimal setengah rata-rata, maksimal 1,5x rata-rata, dan totalnya tepat
  sama dengan koin kotak (contoh 10.000 untuk 10 orang: tiap orang 500–1.500, jumlah 10.000). Kotak punya hitung mundur
  `duration_minutes` dari panel; selama hitung mundur belum selesai belum bisa diklaim. Setelah selesai, kotak bisa diklaim
  selama 5 menit; satu orang hanya sekali, pengirim tidak bisa klaim sendiri, dan sisa yang tidak terklaim dikembalikan ke pengirim.
  Penangkap dengan bagian paling besar ditandai `is_biggest`.
- **Kotak Super**: penangkap hanya ikut daftar tunggu. Saat `end_at` lewat, `luckybox:close-expired` mengundi pemenang dari daftar,
  memotong biaya fitur (`lucky_box_super_percent`, hanya kalau ada pemenang), membagi bagian acak adil ke pemenang, menandai
  bagian terbesar, dan mengembalikan sisanya ke pengirim.
- **Room (venue)**: kotak bisa dilempar ke room (`venue_id`); hanya anggota room itu yang bisa menangkap. Frame room yang dikirim:
  `showluckybox`, `winnerLuckyBox`, `hideluckybox`, `bannerSuperBox` (lewat `box_venue.frame` milik VoiceRooms).
- **Arena / global**: kotak tanpa `venue_id` tampil di arena untuk semua user; frame `showluckybox` / `winnerLuckyBox` / `hideluckybox` juga dikirim ke semua room publik (`box_venue.public_ids`). Kotak Super (global maupun room) mengirim banner `bannerSuperBox` ke semua room publik saat dikirim dan saat pemenang diundi.

## API aplikasi

- `GET /api/box/config` — pengaturan + daftar jenis kotak aktif.
- `GET /api/box/open?venue_id=` — kotak terbuka (tanpa `venue_id`: kotak arena; dengan `venue_id`: kotak room itu) + banner Super terakhir.
- `POST /api/box/send` `{box_id, count?, venue_id?}` — lempar kotak.
- `POST /api/box/pick` `{box_use_id}` — tangkap kotak Normal atau ikut daftar Super.
- `GET /api/box/history` — riwayat kotak yang dikirim dan ditangkap.

## Panel

- `admin/lucky-boxes` — jenis kotak (tipe, koin, jumlah penangkap, gambar, durasi, aktif, urutan).
- `admin/lucky-box-uses` — kotak yang sudah dilempar dan daftar penangkapnya.
- `admin/lucky-box-settings` — durasi kotak Normal (1–168 jam), persen biaya Super (0–90), tempat ikon.

## Pemasangan di server

1. Deploy folder `Modules/LuckyBox`.
2. `php artisan feature:validate luckybox`, lalu `php artisan feature:install luckybox --apply --force`.
3. `php artisan feature:open luckybox` (menyalakan switch aplikasi `luckybox`).
4. `php artisan migrate --force` (tabel `lucky_boxes`, `box_uses`, `box_picks` + baris panel).
5. `php artisan feature:cache --no-interaction` dan `php artisan octane:reload`.
6. Scheduler menjalankan `luckybox:close-expired` tiap 1 menit (pastikan `schedule:run`/`schedule:work` aktif).
