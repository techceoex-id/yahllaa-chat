#!/usr/bin/env bash
set -u
PHP=appgo-appgo-app-1
echo "== uji fungsi AI dari laravel =="
docker exec -w /app "$PHP" php artisan tinker --execute='dump(strlen((string) env("AI_AUTH_KEY")), wa_ai_reply("6285282656572","Tes","Sebutkan nama pemilik aplikasi Yahllaa Chat dalam satu kalimat."));' 2>&1 | tail -6
echo "== kirim teks lewat fungsi kirim =="
docker exec -w /app "$PHP" php artisan tinker --execute='wa_send_text("6285282656572","Tes auto-reply AI Yahllaa aktif. Balas pesan apa pun, nanti dijawab otomatis."); dump("terkirim");' 2>&1 | tail -4
