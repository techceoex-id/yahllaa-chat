<?php
// LiveKit self-hosted: dibaca dari .env lewat config supaya tetap benar saat config di-cache.
return [
    'api_key' => env('LIVEKIT_API_KEY'),
    'api_secret' => env('LIVEKIT_API_SECRET'),
    'url' => env('LIVEKIT_URL', 'wss://livekit.yahllaachat.my.id'),
    'ws_url' => env('LIVEKIT_WS_URL', env('LIVEKIT_URL', 'wss://livekit.yahllaachat.my.id')),
    // Alamat HTTP LiveKit di dalam jaringan Docker, dipakai server (bukan app) untuk
    // ListRooms/ListParticipants: hitungan pengunjung room diambil dari sini.
    'internal_url' => env('LIVEKIT_INTERNAL_URL', 'http://livekit:7880'),
];
