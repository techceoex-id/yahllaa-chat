#!/bin/sh
echo "A_aktif=$(php artisan tinker --execute='echo get_class(app(\Modules\VoiceRooms\Contracts\StreamEngine::class));' 2>&1 | tail -1)"
echo "B_kode=$(grep -n "function streamSendData" -A45 Modules/VoiceRooms/Services/UtdStreamEngine.php | cut -c1-130 | tr "\n" "|")"
