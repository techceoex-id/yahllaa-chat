<?php

use Illuminate\Support\Facades\Route;
use Modules\AgoraRoom\Http\Controllers\RoomController;

Route::middleware(['api', 'auth:sanctum'])->prefix('api/agora-room')->group(function () {
    Route::get('{room}/state', [RoomController::class, 'state']);
    Route::post('{room}/join', [RoomController::class, 'join']);
    Route::post('{room}/seat/take', [RoomController::class, 'take']);
    Route::post('{room}/seat/leave', [RoomController::class, 'leave']);
    Route::post('{room}/seat/move', [RoomController::class, 'move']);
    Route::post('{room}/seat/mute', [RoomController::class, 'mute']);
    Route::post('{room}/member/kick', [RoomController::class, 'kick']);
    Route::post('{room}/admin/add', [RoomController::class, 'addAdmin']);
    Route::post('{room}/admin/remove', [RoomController::class, 'removeAdmin']);
});

// Jalur cadangan tanpa awalan /api. Build aplikasi 1.0.62 mengirim alamat
// relatif sehingga bagian /api hilang dan server menjawab 404. Grup ini
// melayani bentuk /agora-room/{room}/... agar room tetap bisa dibuka tanpa
// menunggu build baru.
Route::middleware(['api', 'auth:sanctum'])->prefix('agora-room')->group(function () {
    Route::get('{room}/state', [RoomController::class, 'state']);
    Route::post('{room}/join', [RoomController::class, 'join']);
    Route::post('{room}/seat/take', [RoomController::class, 'take']);
    Route::post('{room}/seat/leave', [RoomController::class, 'leave']);
    Route::post('{room}/seat/move', [RoomController::class, 'move']);
    Route::post('{room}/seat/mute', [RoomController::class, 'mute']);
    Route::post('{room}/member/kick', [RoomController::class, 'kick']);
    Route::post('{room}/admin/add', [RoomController::class, 'addAdmin']);
    Route::post('{room}/admin/remove', [RoomController::class, 'removeAdmin']);
});
// Jalur darurat untuk alamat yang tertempel: base URL aplikasi berakhir "/api"
// tanpa garis miring, sehingga Dio menghasilkan "/apiagora-room/{room}/join".
Route::middleware(['api', 'auth:sanctum'])->prefix('apiagora-room')->group(function () {
    Route::get('{room}/state', [RoomController::class, 'state']);
    Route::post('{room}/join', [RoomController::class, 'join']);
    Route::post('{room}/seat/take', [RoomController::class, 'take']);
    Route::post('{room}/seat/leave', [RoomController::class, 'leave']);
    Route::post('{room}/seat/move', [RoomController::class, 'move']);
    Route::post('{room}/seat/mute', [RoomController::class, 'mute']);
    Route::post('{room}/member/kick', [RoomController::class, 'kick']);
    Route::post('{room}/admin/add', [RoomController::class, 'addAdmin']);
    Route::post('{room}/admin/remove', [RoomController::class, 'removeAdmin']);
});
// Penanda langkah dari aplikasi: membantu mengetahui panggilan mana yang
// mematikan proses saat menyambung ke Agora.
Route::middleware(['api'])->prefix('api/agora-diag')->group(function () {
    Route::post('/', function (\Illuminate\Http\Request $r) {
        @file_put_contents(storage_path('logs/agora-diag.log'),
            date('c').' '.substr(json_encode($r->all()), 0, 300).PHP_EOL, FILE_APPEND);
        return response()->json(['ok' => true]);
    });
});
// Token LiveKit: JWT HS256 tanpa pustaka tambahan. Dipakai kit UTD (mesinnya LiveKit)
// untuk menyambung ke server LiveKit milik sendiri, gratis.
Route::middleware(['api', 'auth:sanctum'])->prefix('api/livekit')->group(function () {
    Route::post('token', function (\Illuminate\Http\Request $r) {
        $room = (string) ($r->input('room') ?: 'room_1');
        $user = $r->user();
        $uid  = (int) ($user->id ?? 0);
        $name = (string) ($r->input('name') ?: ('user'.$uid));
        $key  = (string) (config('livekit.api_key') ?: env('LIVEKIT_API_KEY', ''));
        $sec  = (string) (config('livekit.api_secret') ?: env('LIVEKIT_API_SECRET', ''));
        if ($key === '' || $sec === '') {
            return response()->json(['success' => false, 'message' => 'LiveKit belum disetel'], 503);
        }
        $now = time();
        $payload = [
            'iss' => $key, 'sub' => $name, 'nbf' => $now - 10, 'exp' => $now + 3600,
            'name' => $name,
            'video' => ['room' => $room, 'roomJoin' => true, 'canPublish' => true, 'canSubscribe' => true],
            'metadata' => json_encode(['user_id' => $uid]),
        ];
        $b64 = function ($d) { return rtrim(strtr(base64_encode(json_encode($d)), '+/', '-_'), '='); };
        $h = $b64(['alg' => 'HS256', 'typ' => 'JWT']);
        $pl = $b64($payload);
        $sig = rtrim(strtr(base64_encode(hash_hmac('sha256', $h.'.'.$pl, $sec, true)), '+/', '-_'), '=');
        return response()->json(['success' => true, 'data' => [
            'url' => (string) (config('livekit.url') ?: env('LIVEKIT_URL', 'wss://livekit.yahllaachat.my.id')),
            'token' => $h.'.'.$pl.'.'.$sig,
            'room' => $room,
        ]]);
    });
});
// Token gaya kit UTD (bentuk datar: token, url, room_name) memakai LiveKit milik sendiri.
Route::middleware(['api', 'auth:sanctum'])->post('api/utd/token', function (\Illuminate\Http\Request $r) {
    @file_put_contents(storage_path('logs/utd-token.log'), date('c').' uid='.((int) ($r->user()->id ?? 0)).' room='.json_encode($r->all()).PHP_EOL, FILE_APPEND);
    $room = (string) ($r->input('room_name') ?: $r->input('room') ?: 'room_1');
    if (!str_starts_with($room, 'room_')) { $room = 'room_'.$room; }
    $user = $r->user();
    $uid  = (int) ($user->id ?? 0);
    $name = (string) ($r->input('name') ?: ($user->name ?? ('user'.$uid)));

    // Kehadiran room (untuk angka pengunjung di daftar room): token diminta
    // setiap kali aplikasi masuk room, jadi di sini kita catat room_visitors.
    // Baris yang tidak diperbarui > 2 menit dianggap sudah keluar.
    try {
        $roomId = (int) preg_replace('/^room_/', '', $room);
        if ($roomId > 0 && $uid > 0 && \Illuminate\Support\Facades\DB::table('rooms')->where('id', $roomId)->exists()) {
            $now = now();
            \Illuminate\Support\Facades\DB::table('room_visitors')->where('user_id', $uid)->where('room_id', '!=', $roomId)->delete();
            $exists = \Illuminate\Support\Facades\DB::table('room_visitors')->where('room_id', $roomId)->where('user_id', $uid)->exists();
            if ($exists) {
                \Illuminate\Support\Facades\DB::table('room_visitors')->where('room_id', $roomId)->where('user_id', $uid)->update(['updated_at' => $now]);
            } else {
                \Illuminate\Support\Facades\DB::table('room_visitors')->insert(['room_id' => $roomId, 'user_id' => $uid, 'created_at' => $now, 'updated_at' => $now]);
            }
            $online = \Illuminate\Support\Facades\DB::table('room_visitors')->where('room_id', $roomId)->count();
            \Illuminate\Support\Facades\DB::table('rooms')->where('id', $roomId)->update(['count_room_socket' => $online]);
        }
    } catch (\Throwable $e) {
        // kehadiran tidak boleh menggagalkan token
    }
    $key  = (string) (config('livekit.api_key') ?: env('LIVEKIT_API_KEY', ''));
    $sec  = (string) (config('livekit.api_secret') ?: env('LIVEKIT_API_SECRET', ''));
    if ($key === '' || $sec === '') {
        return response()->json(['message' => 'LiveKit belum disetel'], 503);
    }
    $now = time();
    $payload = [
        // Identitas LiveKit = id user (tanpa sufiks acak): daftar Online User, kursi,
        // dan profil mencocokkan peserta dengan id user. Sesi ganda tetap dijaga
        // LiveKit (identitas sama → sesi lama diputus).
        'iss' => $key, 'sub' => (string) $uid, 'nbf' => $now - 10, 'exp' => $now + 3600,
        'name' => $name, // uniq_conn
        'video' => ['room' => $room, 'roomJoin' => true, 'canPublish' => true, 'canSubscribe' => true],
        'metadata' => json_encode(['user_id' => $uid, 'name' => $name]),
    ];
    $b64 = function ($d) { return rtrim(strtr(base64_encode(json_encode($d)), '+/', '-_'), '='); };
    $h = $b64(['alg' => 'HS256', 'typ' => 'JWT']);
    $pl = $b64($payload);
    $sig = rtrim(strtr(base64_encode(hash_hmac('sha256', $h.'.'.$pl, $sec, true)), '+/', '-_'), '=');
    return response()->json([
        'token' => $h.'.'.$pl.'.'.$sig,
        'url' => (string) (config('livekit.url') ?: env('LIVEKIT_URL', 'wss://livekit.yahllaachat.my.id')),
        'ws_url' => (string) (config('livekit.url') ?: env('LIVEKIT_URL', 'wss://livekit.yahllaachat.my.id')),
        'room_name' => $room,
        // Bearer untuk panggilan API kit (/api/v1/rooms/...): harus token Sanctum
        // yang dikenal middleware auth:sanctum, bukan hash. Dipakai kit untuk
        // ambil kursi, mute, kick, dan moderator.
        // Token SERVICE (abilities ['service']): tidak dihitung sebagai sesi perangkat
        // oleh CheckLatestToken (single-device). Token sesi biasa (['*']) akan
        // menggantikan token login aplikasi → 505 "another device" → logout.
        'user_token' => (function () use ($user) {
            $user->tokens()->where('name', 'utd-room')->where('abilities', 'like', '%"service"%')->delete();
            return $user->createToken('utd-room', ['service'])->plainTextToken;
        })(),
        'user_token_expires_in' => 3600,
    ]);
});
// Endpoint bentuk kit UTD (/api/v1/rooms/...) di atas tabel kursi kita sendiri.
Route::middleware(['api'])->prefix('api/v1/rooms')->group(function () {
    \Illuminate\Support\Facades\Route::pattern('room', '[0-9A-Za-z_-]+');
    \Illuminate\Support\Facades\Event::listen(\Illuminate\Routing\Events\RouteMatched::class, function ($e) { $r=$e->request; if (str_contains($r->path(), 'v1/rooms')) { @file_put_contents(storage_path('logs/seat-req.log'), date('c').' '.$r->method().' /'.$r->path().' body='.json_encode($r->all()).' uid='.((int)($r->user()->id ?? 0)).PHP_EOL, FILE_APPEND); } });
    $snapshot = function (int $roomId) {
        $svc = new \Modules\AgoraRoom\Services\RoomService();
        $room = $svc->room($roomId);
        $st = $svc->state($room, 0);
        $count = (int) ($st['room']['seats'] ?? 0);
        $rows = \Illuminate\Support\Facades\DB::table('room_microphones as m')
            ->leftJoin('users as u', 'u.id', '=', 'm.user_id')
            ->where('m.room_id', $roomId)
            ->get(['m.position', 'm.user_id', 'm.status', 'u.name']);
        $byPos = [];
        foreach ($rows as $r) { $byPos[(int) $r->position] = $r; }
        $locked = (array) \Illuminate\Support\Facades\Cache::get('agora_room_locked_' . $roomId, []);
        $seats = [];
        for ($i = 0; $i < $count; $i++) {
            $r = $byPos[$i] ?? null;
            $seats[] = [
                'seat_index' => $i,
                'occupant_identity' => $r ? (string) $r->user_id : null,
                'locked' => in_array($i, $locked, true) ? 1 : 0,
                'reserved_for' => null,
                'muted' => $r ? ((int) $r->status === 2) : false,
                'attributes' => $r ? (function () use ($r) {
                    $attrs = ['name' => (string) ($r->name ?? '')];
                    // Warna nama (VIP center / name color) dan atribut tampilan lain
                    // yang sama seperti yang dikirim token engine: tanpa ini kursi
                    // hanya punya 'name' sehingga nama tampil tanpa warna.
                    try {
                        $u = \App\Models\User::find((int) $r->user_id);
                        if ($u) {
                            $extra = \App\Support\IdentityAttributes::forToken((int) $r->user_id);
                            foreach (['ncolor', 'fr', 'frt'] as $k) {
                                if (! empty($extra[$k])) { $attrs[$k] = (string) $extra[$k]; }
                            }
                        }
                    } catch (\Throwable $e) {
                        // atribut tambahan tidak boleh menggagalkan snapshot kursi
                    }
                    return $attrs;
                })() : [],
            ];
        }
        $revKey = 'agora_room_seat_rev_' . $roomId;
        $rev = (int) \Illuminate\Support\Facades\Cache::increment($revKey);
        if ($rev <= 0) { $rev = 1; \Illuminate\Support\Facades\Cache::put($revKey, 1, 86400); }
        $grid = [
            'seat_count' => $count,
            'seat_mode' => 'free',
            'mode_id' => ((string) ($room->mode ?? '')) ?: null,
            'seats' => $seats,
            'requests' => [],
            'rev' => $rev,
        ];
        return response()->json($grid);
    };

    // Kirim pesan data LiveKit (mis. _seat_update) ke semua penghuni room.
    $pushLiveKit = function (int $roomId, array $payload, ?array $to = null): void {
        try {
            $key = (string) (config('livekit.api_key') ?: env('LIVEKIT_API_KEY', ''));
            $sec = (string) (config('livekit.api_secret') ?: env('LIVEKIT_API_SECRET', ''));
            $base = rtrim((string) (config('livekit.internal_url') ?: env('LIVEKIT_INTERNAL_URL', 'http://livekit:7880')), '/');
            if ($key === '' || $sec === '') return;
            $roomName = 'room_' . $roomId;
            $b64 = fn ($d) => rtrim(strtr(base64_encode(json_encode($d)), '+/', '-_'), '=');
            $now = time();
            $jwt = $b64(['alg' => 'HS256', 'typ' => 'JWT']) . '.' . $b64([
                'iss' => $key, 'sub' => $key, 'nbf' => $now - 10, 'exp' => $now + 300,
                'video' => ['roomAdmin' => true, 'room' => $roomName],
            ]);
            $jwt .= '.' . rtrim(strtr(base64_encode(hash_hmac('sha256', $jwt, $sec, true)), '+/', '-_'), '=');
            \Illuminate\Support\Facades\Http::withHeaders(['Authorization' => 'Bearer ' . $jwt])
                ->acceptJson()->timeout(1)->connectTimeout(1)
                ->post($base . '/twirp/livekit.RoomService/SendData', array_filter([
                    'room' => $roomName,
                    'data' => base64_encode(json_encode($payload)),
                    'kind' => 'RELIABLE',
                    'destination_identities' => $to ? array_values(array_map('strval', $to)) : null,
                ], fn ($v) => $v !== null));
        } catch (\Throwable $e) {
            // realtime tidak boleh menggagalkan aksi kursi
        }
    };

    // Respons mutasi: sertakan 'state' (grid) supaya kit langsung menerapkan
    // kursi baru, lalu broadcast _seat_update ke semua peserta.
    $mutated = function (int $roomId, $snapshot) use ($pushLiveKit) {
        $grid = $snapshot($roomId)->getData(true);
        $pushLiveKit($roomId, array_merge(['type' => '_seat_update'], $grid));
        return response()->json(array_merge($grid, ['state' => $grid]));
    };

    // Webhook LiveKit: saat peserta benar-benar keluar dari room (aplikasi ditutup / koneksi putus),
    // kursi miknya dikosongkan. Tanpa ini baris room_microphones tetap menempel ("kursi kosong tapi
    // diklik ada user"). LiveKit menandatangani webhook dengan JWT HS256 memakai API secret kita.
    Route::post('livekit/webhook', function (\Illuminate\Http\Request $r) use ($snapshot, $pushLiveKit) {
        $key = (string) (config('livekit.api_key') ?: env('LIVEKIT_API_KEY', ''));
        $sec = (string) (config('livekit.api_secret') ?: env('LIVEKIT_API_SECRET', ''));
        $tok = trim((string) preg_replace('/^Bearer\s+/i', '', (string) $r->header('Authorization', '')));
        $parts = explode('.', $tok);
        if (count($parts) !== 3 || $key === '' || $sec === '') {
            return response()->json(['ok' => false], 401);
        }
        [$h64, $p64, $s64] = $parts;
        $expected = rtrim(strtr(base64_encode(hash_hmac('sha256', $h64 . '.' . $p64, $sec, true)), '+/', '-_'), '=');
        if (! hash_equals($expected, $s64)) {
            return response()->json(['ok' => false], 401);
        }
        $claims = json_decode((string) base64_decode(strtr($p64, '-_', '+/')), true);
        if (! is_array($claims) || ($claims['iss'] ?? '') !== $key) {
            return response()->json(['ok' => false], 401);
        }
        $raw = $r->getContent();
        if (isset($claims['sha256']) && ! hash_equals((string) $claims['sha256'], base64_encode(hash('sha256', $raw, true)))) {
            return response()->json(['ok' => false], 401);
        }

        $event = (string) ($r->input('event') ?? '');
        $roomName = (string) ($r->input('room.name') ?? '');
        $roomId = preg_match('/^room_(\d+)$/', $roomName, $m) ? (int) $m[1] : 0;
        if ($roomId <= 0) {
            return response()->json(['ok' => true]);
        }
        $db = \Illuminate\Support\Facades\DB::table('room_microphones');

        if ($event === 'room_finished') {
            (clone $db)->where('room_id', $roomId)->delete();
            return response()->json(['ok' => true]);
        }

        if ($event === 'participant_left') {
            $identity = (string) ($r->input('participant.identity') ?? '');
            $uid = (int) explode('-', $identity)[0];
            if ($uid > 0 && (clone $db)->where('room_id', $roomId)->where('user_id', $uid)->exists()) {
                // Reconnect memutus sesi lama dengan identity yang sama: hanya kosongkan kursi bila user benar-benar tidak ada lagi.
                $stillThere = \Modules\AgoraRoom\Services\LiveKitPresence::isPresent($roomId, $uid);
                if ($stillThere === false) {
                    (clone $db)->where('room_id', $roomId)->where('user_id', $uid)->delete();
                    $grid = $snapshot($roomId)->getData(true);
                    $pushLiveKit($roomId, array_merge(['type' => '_seat_update'], $grid));
                }
            }
        }

        return response()->json(['ok' => true]);
    });

    Route::get('{room}/seats', function ($room) use ($snapshot) { return $snapshot((int) $room); });
    Route::get('{room}/seats/{seat}', function ($room) use ($snapshot) { return $snapshot((int) $room); });

    Route::post('{room}/seats/{seat}/take', function (\Illuminate\Http\Request $r, $room, $seat) use ($snapshot, $mutated) {
        $roomId = (int) $room; $pos = (int) $seat; $uid = (int) explode('-', (string) ($r->input('identity') ?: ($r->user()->id ?? 0)))[0];
        $lockedSeats = (array) \Illuminate\Support\Facades\Cache::get('agora_room_locked_' . $roomId, []);
        if (in_array($pos, $lockedSeats, true)) { return response()->json(['message' => 'Kursi itu dikunci.'], 409); }
        $db = \Illuminate\Support\Facades\DB::table('room_microphones');
        $holder = (clone $db)->where('room_id', $roomId)->where('position', $pos)->first();
        if ($holder && (int) $holder->user_id !== $uid) { return response()->json(['message' => 'Kursi itu sudah dipakai.'], 409); }
        $mine = (clone $db)->where('room_id', $roomId)->where('user_id', $uid)->first();
        if ($mine) {
            (clone $db)->where('id', $mine->id)->update(['position' => $pos, 'status' => 1, 'updated_at' => now()]);
        } else {
            (clone $db)->insert(['room_id' => $roomId, 'user_id' => $uid, 'position' => $pos, 'status' => 1, 'created_at' => now(), 'updated_at' => now()]);
        }
        return $mutated($roomId, $snapshot);
    });

    Route::post('{room}/seats/leave', function (\Illuminate\Http\Request $r, $room) use ($snapshot, $mutated) {
        \Illuminate\Support\Facades\DB::table('room_microphones')
            ->where('room_id', (int) $room)->where('user_id', (int) explode('-', (string) ($r->input('identity') ?: ($r->user()->id ?? 0)))[0])->delete();
        return $mutated((int) $room, $snapshot);
    });

    Route::post('{room}/seats/{seat}/mute', function (\Illuminate\Http\Request $r, $room, $seat) use ($snapshot, $mutated) {
        $db = \Illuminate\Support\Facades\DB::table('room_microphones');
        $uid = (int) explode('-', (string) ($r->input('identity') ?: 0))[0];
        if ($uid > 0) {
            (clone $db)->where('room_id', (int) $room)->where('user_id', $uid)->update(['status' => 2, 'updated_at' => now()]);
        } else {
            (clone $db)->where('room_id', (int) $room)->where('position', (int) $seat)->update(['status' => 2, 'updated_at' => now()]);
        }
        return $mutated((int) $room, $snapshot);
    });

    Route::post('{room}/seats/{seat}/unmute', function (\Illuminate\Http\Request $r, $room, $seat) use ($snapshot, $mutated) {
        $db = \Illuminate\Support\Facades\DB::table('room_microphones');
        $uid = (int) explode('-', (string) ($r->input('identity') ?: 0))[0];
        if ($uid > 0) {
            (clone $db)->where('room_id', (int) $room)->where('user_id', $uid)->update(['status' => 1, 'updated_at' => now()]);
        } else {
            (clone $db)->where('room_id', (int) $room)->where('position', (int) $seat)->update(['status' => 1, 'updated_at' => now()]);
        }
        return $mutated((int) $room, $snapshot);
    });

    Route::post('{room}/seats/{seat}/kick', function ($room, $seat) use ($snapshot, $mutated, $pushLiveKit) {
        $roomId = (int) $room; $pos = (int) $seat;
        $row = \Illuminate\Support\Facades\DB::table('room_microphones')
            ->where('room_id', $roomId)->where('position', $pos)->first();
        $uid = $row ? (int) $row->user_id : 0;
        \Illuminate\Support\Facades\DB::table('room_microphones')
            ->where('room_id', $roomId)->where('position', $pos)->delete();
        if ($uid > 0) {
            // Beri tahu user yang dikeluarkan agar aplikasinya menurunkan kursi
            // (kit membaca `_removed` → _forgetSeatBeforeDrop + onRemoved) dan
            // putuskan dari room LiveKit bila masih terhubung.
            $pushLiveKit($roomId, ['type' => '_removed', 'identity' => (string) $uid, 'reason' => 'kicked'], [(string) $uid]);
            try {
                $key = (string) (config('livekit.api_key') ?: env('LIVEKIT_API_KEY', '')); $sec = (string) (config('livekit.api_secret') ?: env('LIVEKIT_API_SECRET', ''));
                $base = rtrim((string) (config('livekit.internal_url') ?: env('LIVEKIT_INTERNAL_URL', 'http://livekit:7880')), '/');
                if ($key !== '' && $sec !== '') {
                    $b64 = fn ($d) => rtrim(strtr(base64_encode(json_encode($d)), '+/', '-_'), '=');
                    $now = time();
                    $jwt = $b64(['alg' => 'HS256', 'typ' => 'JWT']) . '.' . $b64(['iss' => $key, 'sub' => $key, 'nbf' => $now - 10, 'exp' => $now + 300, 'video' => ['roomAdmin' => true, 'room' => 'room_' . $roomId]]);
                    $jwt .= '.' . rtrim(strtr(base64_encode(hash_hmac('sha256', $jwt, $sec, true)), '+/', '-_'), '=');
                    \Illuminate\Support\Facades\Http::withHeaders(['Authorization' => 'Bearer ' . $jwt])->acceptJson()->timeout(1)->connectTimeout(1)
                        ->post($base . '/twirp/livekit.RoomService/RemoveParticipant', ['room' => 'room_' . $roomId, 'identity' => (string) $uid]);
                }
            } catch (\Throwable $e) {}
        }
        return $mutated($roomId, $snapshot);
    });

    Route::post('{room}/seats/move', function (\Illuminate\Http\Request $r, $room) use ($snapshot, $mutated) {
        // Kit mengirim {"identity": ..., "target_seat": n}; terima juga to/position.
        $to = (int) ($r->input('target_seat') ?? $r->input('to') ?? $r->input('position') ?? 0);
        $roomId = (int) $room;
        $uid = (int) explode('-', (string) ($r->input('identity') ?: ($r->user()->id ?? 0)))[0];
        $db = \Illuminate\Support\Facades\DB::table('room_microphones');
        $mine = (clone $db)->where('room_id', $roomId)->where('user_id', $uid)->first();
        $lockedSeats = (array) \Illuminate\Support\Facades\Cache::get('agora_room_locked_' . $roomId, []);
        if (in_array($to, $lockedSeats, true)) {
            return response()->json(['message' => 'Kursi itu dikunci.'], 409);
        }
        $holder = (clone $db)->where('room_id', $roomId)->where('position', $to)->first();
        if ($holder && (int) $holder->user_id !== $uid) {
            return response()->json(['message' => 'Kursi itu sudah dipakai.'], 409);
        }
        if ($mine) {
            (clone $db)->where('id', $mine->id)->update(['position' => $to, 'status' => 1, 'updated_at' => now()]);
        } else {
            // Belum duduk: pindah kursi berarti duduk di kursi tujuan, bukan galat 409. Galat di sini membuat
            // kit menganggap kursinya dicabut dan pemakainya terpental keluar room.
            (clone $db)->insert(['room_id' => $roomId, 'user_id' => $uid, 'position' => $to, 'status' => 1, 'created_at' => now(), 'updated_at' => now()]);
        }
        return $mutated($roomId, $snapshot);
    });

    // Kunci kursi: status disimpan di cache per room (posisi 0-based).
    $setLocked = function (int $roomId, callable $fn) use ($snapshot, $mutated) {
        $key = 'agora_room_locked_' . $roomId;
        $locked = (array) \Illuminate\Support\Facades\Cache::get($key, []);
        $locked = array_values(array_unique(array_map('intval', $fn($locked))));
        \Illuminate\Support\Facades\Cache::put($key, $locked, 86400);
        return $mutated($roomId, $snapshot);
    };
    Route::post('{room}/seats/{seat}/lock', function ($room, $seat) use ($setLocked) {
        return $setLocked((int) $room, fn ($l) => array_merge($l, [(int) $seat]));
    });
    Route::post('{room}/seats/{seat}/unlock', function ($room, $seat) use ($setLocked) {
        return $setLocked((int) $room, fn ($l) => array_values(array_filter($l, fn ($p) => $p !== (int) $seat)));
    });
    Route::post('{room}/seats/lock-all', function ($room) use ($setLocked, $snapshot) {
        $count = (int) ($snapshot((int) $room)->getData(true)['seat_count'] ?? 0);
        return $setLocked((int) $room, function ($l) use ($count) {
            $all = [];
            for ($i = 1; $i < $count; $i++) { $all[] = $i; }
            return $all;
        });
    });
    Route::post('{room}/seats/unlock-all', function ($room) use ($setLocked) {
        return $setLocked((int) $room, fn ($l) => []);
    });
    foreach (['reassert'] as $noop) {
        Route::post('{room}/seats/' . $noop, function ($room) use ($snapshot) { return $snapshot((int) $room); });
        Route::post('{room}/seats/{seat}/' . $noop, function ($room) use ($snapshot) { return $snapshot((int) $room); });
    }
    // Ganti jumlah kursi / mode mic dari pemilih di aplikasi. Kit memanggil
    // POST /api/v1/rooms/:id/seats/setup {identity, seat_count, seat_mode, mode_id, occupant_policy}; dulu ini noop,
    // sehingga pilihan 16 / 12 / 10 kursi tidak pernah sampai ke server dan room tetap 9 kursi.
    Route::post('{room}/seats/setup', function (\Illuminate\Http\Request $r, $room) use ($snapshot, $mutated) {
        $roomId = (int) $room;
        $uid = (int) explode('-', (string) ($r->input('identity') ?: ($r->user()->id ?? '0')))[0];
        $row = \Illuminate\Support\Facades\DB::table('rooms')->where('id', $roomId)->first();
        if (! $row) {
            return response()->json(['message' => 'Room tidak ada.'], 404);
        }
        $owner = (int) $row->uid === $uid;
        $admin = \Illuminate\Support\Facades\DB::table('room_administrators')
            ->where('room_id', $roomId)->where('user_id', $uid)->exists();
        if ($uid <= 0 || (! $owner && ! $admin)) {
            return response()->json(['message' => 'Hanya pemilik atau admin room yang bisa mengganti mode mic.'], 403);
        }

        $count = (int) $r->input('seat_count', 0);
        $modeId = (string) ($r->input('mode_id') ?? '');
        // Tanpa mode_id, jumlah kursinya yang menentukan mode (16 / 12 / 10 / 9).
        if ($modeId === '') {
            $modeId = (string) (['16' => '1', '12' => '2', '10' => '13', '9' => '3'][(string) $count] ?? '');
        }
        if ($modeId !== '') {
            $modeSeats = \Modules\VoiceRooms\Services\RoomModeService::seats($modeId);
            if ($modeSeats !== null && (int) $modeSeats > 0) {
                $count = (int) $modeSeats;
            }
        }
        if ($count < 2 || $count > 40) {
            return response()->json(['message' => 'Jumlah kursi di luar jangkauan.'], 422);
        }

        $policy = (string) ($r->input('occupant_policy') ?: 'retain');
        \Illuminate\Support\Facades\DB::transaction(function () use ($roomId, $count, $modeId, $policy) {
            $upd = ['updated_at' => now()];
            if ($modeId !== '') {
                $upd['mode'] = $modeId;
            }
            \Illuminate\Support\Facades\DB::table('rooms')->where('id', $roomId)->update($upd);
            if ($policy === 'clear') {
                \Illuminate\Support\Facades\DB::table('room_microphones')->where('room_id', $roomId)->delete();
            } else {
                // Hanya kursi yang tidak ada lagi di layout baru yang dilepas; yang lain tetap duduk.
                \Illuminate\Support\Facades\DB::table('room_microphones')
                    ->where('room_id', $roomId)->where('position', '>=', $count)->delete();
            }
        });

        return $mutated($roomId, $snapshot);
    });

    // ── Role (admin) & speaker (invite mic) ────────────────────────────────
    $uidOf = function (\Illuminate\Http\Request $r, $key = 'identity') {
        $v = (string) ($r->input($key) ?: ($r->user()->id ?? 0));
        return (int) explode('-', $v)[0];
    };
    $roomIdOf = fn ($room) => (int) $room;
    $isOwner = function (int $roomId, int $uid) {
        $row = \Illuminate\Support\Facades\DB::table('rooms')->where('id', $roomId)->first();
        return $row && (int) $row->uid === $uid;
    };
    $isAdmin = fn (int $roomId, int $uid) => \Illuminate\Support\Facades\DB::table('room_administrators')->where('room_id', $roomId)->where('user_id', $uid)->exists();
    $firstFreeSeat = function (int $roomId): ?int {
        $svc = new \Modules\AgoraRoom\Services\RoomService();
        $room = $svc->room($roomId);
        $count = $svc->seatCount($room);
        $locked = (array) \Illuminate\Support\Facades\Cache::get('agora_room_locked_' . $roomId, []);
        $taken = \Illuminate\Support\Facades\DB::table('room_microphones')->where('room_id', $roomId)->pluck('position')->map(fn ($p) => (int) $p)->all();
        for ($i = 1; $i < $count; $i++) {
            if (in_array($i, $locked, true)) continue;
            if (in_array($i, $taken, true)) continue;
            return $i;
        }
        return null;
    };
    $seatUser = function (int $roomId, int $uid, ?int $seat) use ($firstFreeSeat): ?int {
        $pos = $seat ?? $firstFreeSeat($roomId);
        if ($pos === null) return null;
        $db = \Illuminate\Support\Facades\DB::table('room_microphones');
        $holder = (clone $db)->where('room_id', $roomId)->where('position', $pos)->first();
        if ($holder && (int) $holder->user_id !== $uid) return null;
        $mine = (clone $db)->where('room_id', $roomId)->where('user_id', $uid)->first();
        if ($mine) {
            (clone $db)->where('id', $mine->id)->update(['position' => $pos, 'status' => 1, 'updated_at' => now()]);
        } else {
            (clone $db)->insert(['room_id' => $roomId, 'user_id' => $uid, 'position' => $pos, 'status' => 1, 'created_at' => now(), 'updated_at' => now()]);
        }
        return $pos;
    };

    // PUT participants/{target}/role  (owner only) → admin / audience
    Route::put('{room}/participants/{target}/role', function (\Illuminate\Http\Request $r, $room, $target) use ($roomIdOf, $uidOf, $isOwner, $isAdmin, $pushLiveKit) {
        $roomId = $roomIdOf($room);
        $actor = $uidOf($r, 'actor_identity');
        $tid = (int) explode('-', (string) $target)[0];
        $role = (string) $r->input('role', 'audience');
        if (! $isOwner($roomId, $actor)) {
            return response()->json(['message' => 'Only the room owner can change roles.'], 403);
        }
        $db = \Illuminate\Support\Facades\DB::table('room_administrators');
        $was = $isAdmin($roomId, $tid);
        $prev = $was ? 'admin' : 'audience';
        if ($role === 'admin') {
            if (! $was) {
                $db->insert(['room_id' => $roomId, 'user_id' => $tid, 'permissions' => json_encode(['mute', 'kick', 'seat']), 'assigned_by' => $actor, 'assigned_at' => now(), 'created_at' => now(), 'updated_at' => now()]);
            }
        } else {
            $db->where('room_id', $roomId)->where('user_id', $tid)->delete();
        }
        $pushLiveKit($roomId, ['type' => '_role_change', 'identity' => (string) $tid, 'role' => $role === 'admin' ? 'admin' : 'audience', 'previous_role' => $prev]);
        return response()->json(['identity' => (string) $tid, 'role' => $role === 'admin' ? 'admin' : 'audience', 'previous_role' => $prev]);
    
});
// ── Chat room suara (modul kita) ───────────────────────────────────────────
// Aplikasi memanggil endpoint chat saat masuk room suara: GET /api/v1/rooms/{id}/messages
// dan POST /api/Chat-room/{id}/read. Endpoint modul Chat memeriksa keanggotaan chat_rooms
// dan membalas 403 untuk id room suara — aplikasi membacanya sebagai sesi tidak sah
// ("You were signed out"). Di sini id room suara dilayani langsung dan selalu 200.
Route::middleware(['api', 'auth:sanctum'])->group(function () {
    $voiceMessages = function (\Illuminate\Http\Request $r, $room) {
        $id = (int) $room;
        $exists = \Illuminate\Support\Facades\DB::table('rooms')->where('id', $id)->exists();
        if (! $exists) {
            return response()->json(['success' => false, 'message' => __('Room not found')], 404);
        }
        $limit = min(max((int) $r->integer('limit', 30), 1), 100);
        $askedAt = now()->timestamp;
        $rows = [];
        // Bila ada chat_rooms dengan id yang sama DAN bertipe room suara, pakai pesannya.
        $chatRoom = \Illuminate\Support\Facades\DB::table('chat_rooms')->where('id', $id)->first();
        $isVoiceChat = $chatRoom && in_array((string) ($chatRoom->type ?? ''), ['voice_room', 'voice-room', 'room'], true);
        if ($isVoiceChat) {
            $q = \Illuminate\Support\Facades\DB::table('chat_messages')
                ->where('chat_room_id', $id)->where('status', '!=', 'deleted');
            if ($r->filled('since_seq')) {
                $q->where('server_seq', '>', (int) $r->integer('since_seq'))->orderBy('server_seq');
            } else {
                if ($r->filled('before_seq')) $q->where('server_seq', '<', (int) $r->integer('before_seq'));
                $q->orderByDesc('server_seq');
            }
            $msgs = $q->limit($limit)->get();
            $rows = $msgs->map(fn ($m) => [
                'id' => (int) $m->id,
                'chat_room_id' => (int) $m->chat_room_id,
                'user_id' => (int) $m->user_id,
                'server_seq' => (int) $m->server_seq,
                'kind' => $m->kind,
                'message' => (string) ($m->message ?? ''),
                'type' => $m->type,
                'file' => $m->file,
                'created_at' => $m->created_at,
                'edited_at' => $m->edited_at,
            ])->values()->all();
        }
        return response()->json([
            'success' => true,
            'data' => $rows,
            'edits' => [],
            'paginates' => [
                'server_time' => $askedAt,
                'mode' => $r->filled('since_seq') ? 'since' : 'before',
                'limit' => $limit,
                'has_more' => false,
                'edits_has_more' => false,
                'edits_cursor' => null,
                'room_last_seq' => 0,
                'my_last_read_seq' => 0,
                'edit_window_minutes' => 0,
            ],
        ]);
    };

    Route::get('api/v1/rooms/{room}/messages', $voiceMessages);
    Route::post('api/Chat-room/{room}/read', function (\Illuminate\Http\Request $r, $room) {
        $id = (int) $room;
        if (\Illuminate\Support\Facades\DB::table('rooms')->where('id', $id)->exists()) {
            return response()->json(['success' => true, 'message' => __('success'), 'data' => ['last_read_seq' => (int) ($r->input('last_read_seq') ?? 0)]]);
        }
        return response()->json(['success' => false, 'message' => __('permission denied')], 403);
    });
    Route::post('api/Chat-room/ensure', function (\Illuminate\Http\Request $r) {
        return response()->json(['success' => true, 'data' => ['id' => (int) ($r->input('room_id') ?? $r->input('id') ?? 0)]]);
    });

});

    // GET participants/by-role
    Route::get('{room}/participants/by-role', function (\Illuminate\Http\Request $r, $room) {
        $roomId = (int) $room;
        $role = (string) $r->query('role', 'admin');
        $rows = $role === 'admin'
            ? \Illuminate\Support\Facades\DB::table('room_administrators as a')->leftJoin('users as u', 'u.id', '=', 'a.user_id')->where('a.room_id', $roomId)->get(['a.user_id', 'u.name'])
            : collect();
        $users = $rows->map(fn ($x) => ['identity' => (string) $x->user_id, 'name' => (string) ($x->name ?? ''), 'role' => $role])->values()->all();
        return response()->json(['users' => $users, 'page' => 1, 'per_page' => 20, 'has_more' => false]);
    });

    // POST speakers/invite  (owner/admin invites a listener to a seat)
    Route::post('{room}/speakers/invite', function (\Illuminate\Http\Request $r, $room) use ($uidOf, $isOwner, $isAdmin, $pushLiveKit) {
        $roomId = (int) $room;
        $actor = $uidOf($r, 'identity');
        if (! ($isOwner($roomId, $actor) || $isAdmin($roomId, $actor))) {
            return response()->json(['message' => 'Only the host or an admin can invite.'], 403);
        }
        $target = (int) explode('-', (string) $r->input('target_identity', ''))[0];
        if ($target <= 0) return response()->json(['message' => 'invalid target'], 422);
        $id = (int) \Illuminate\Support\Facades\Cache::increment('agora_invite_seq');
        if ($id <= 0) { \Illuminate\Support\Facades\Cache::put('agora_invite_seq', 1, 86400); $id = 1; }
        $seat = $r->input('seat_index');
        $expires = (int) ($r->input('expires_in') ?? 120);
        $inv = ['id' => $id, 'room_id' => $roomId, 'from' => $actor, 'target' => $target, 'seat_index' => $seat === null ? null : (int) $seat, 'expires_at' => now()->timestamp + max(10, min($expires, 600))];
        \Illuminate\Support\Facades\Cache::put('agora_invite_' . $id, $inv, 900);
        $payload = ['type' => '_speaker_invitation', 'invitation_id' => $id, 'identity' => (string) $actor, 'from_identity' => (string) $actor, 'target_identity' => (string) $target, 'expires_in' => max(10, min($expires, 600))];
        if ($seat !== null) $payload['seat_index'] = (int) $seat;
        $pushLiveKit($roomId, $payload, [$target]);
        return response()->json(['invitation_id' => $id]);
    });

    // POST speakers/invitations/{id}/accept
    Route::post('{room}/speakers/invitations/{inv}/accept', function (\Illuminate\Http\Request $r, $room, $inv) use ($uidOf, $seatUser, $pushLiveKit, $mutated, $snapshot) {
        $roomId = (int) $room;
        $uid = $uidOf($r, 'identity');
        $data = \Illuminate\Support\Facades\Cache::get('agora_invite_' . (int) $inv);
        if (! $data || (int) $data['room_id'] !== $roomId) return response()->json(['message' => 'Invitation not found.'], 404);
        if (now()->timestamp > (int) $data['expires_at']) {
            \Illuminate\Support\Facades\Cache::forget('agora_invite_' . (int) $inv);
            $pushLiveKit($roomId, ['type' => '_speaker_invitation_expired', 'invitation_id' => (int) $inv, 'identity' => (string) $data['target']], [(int) $data['target'], (int) $data['from']]);
            return response()->json(['message' => 'Invitation expired.'], 410);
        }
        $seat = $seatUser($roomId, $uid, isset($data['seat_index']) ? (int) $data['seat_index'] : null);
        if ($seat === null) return response()->json(['message' => 'No seat available.'], 409);
        \Illuminate\Support\Facades\Cache::forget('agora_invite_' . (int) $inv);
        $grid = $snapshot($roomId)->getData(true);
        $pushLiveKit($roomId, array_merge(['type' => '_seat_update'], $grid));
        $pushLiveKit($roomId, ['type' => '_speaker_invitation_accepted', 'invitation_id' => (int) $inv, 'identity' => (string) $uid, 'seat_index' => $seat], [(int) $data['from']]);
        return response()->json(array_merge($grid, ['state' => $grid, 'invitation_id' => (int) $inv, 'seat_index' => $seat]));
    });

    // POST speakers/invitations/{id}/decline
    Route::post('{room}/speakers/invitations/{inv}/decline', function (\Illuminate\Http\Request $r, $room, $inv) use ($uidOf, $pushLiveKit) {
        $roomId = (int) $room;
        $uid = $uidOf($r, 'identity');
        $data = \Illuminate\Support\Facades\Cache::get('agora_invite_' . (int) $inv);
        \Illuminate\Support\Facades\Cache::forget('agora_invite_' . (int) $inv);
        if ($data) {
            $pushLiveKit($roomId, ['type' => '_speaker_invitation_declined', 'invitation_id' => (int) $inv, 'identity' => (string) $uid], [(int) $data['from']]);
        }
        return response()->json(['invitation_id' => (int) $inv, 'declined' => true]);
    });

    // Speaker requests (mode request)
    Route::post('{room}/speakers/request', function (\Illuminate\Http\Request $r, $room) use ($uidOf, $pushLiveKit) {
        $roomId = (int) $room;
        $uid = $uidOf($r, 'identity');
        $id = (int) \Illuminate\Support\Facades\Cache::increment('agora_req_seq');
        if ($id <= 0) { \Illuminate\Support\Facades\Cache::put('agora_req_seq', 1, 86400); $id = 1; }
        $row = ['id' => $id, 'room_id' => $roomId, 'identity' => $uid, 'created_at' => now()->toIso8601String()];
        \Illuminate\Support\Facades\Cache::put('agora_req_' . $id, $row, 3600);
        $list = (array) \Illuminate\Support\Facades\Cache::get('agora_req_list_' . $roomId, []);
        $list[] = $row;
        \Illuminate\Support\Facades\Cache::put('agora_req_list_' . $roomId, $list, 3600);
        $pushLiveKit($roomId, array_merge(['type' => '_speaker_request'], $row));
        return response()->json(['request_id' => $id]);
    });
    Route::delete('{room}/speakers/request', function (\Illuminate\Http\Request $r, $room) use ($uidOf) {
        $roomId = (int) $room; $uid = $uidOf($r, 'identity');
        $list = (array) \Illuminate\Support\Facades\Cache::get('agora_req_list_' . $roomId, []);
        $keep = [];
        foreach ($list as $row) {
            if ((int) $row['identity'] === $uid) { \Illuminate\Support\Facades\Cache::forget('agora_req_' . $row['id']); continue; }
            $keep[] = $row;
        }
        \Illuminate\Support\Facades\Cache::put('agora_req_list_' . $roomId, $keep, 3600);
        return response()->json(['cancelled' => true]);
    });
    Route::get('{room}/speakers/requests', function ($room) {
        $roomId = (int) $room;
        $list = array_values((array) \Illuminate\Support\Facades\Cache::get('agora_req_list_' . $roomId, []));
        return response()->json(['requests' => $list]);
    });
    Route::post('{room}/speakers/requests/{req}/approve', function (\Illuminate\Http\Request $r, $room, $req) use ($uidOf, $isOwner, $isAdmin, $seatUser, $pushLiveKit, $snapshot) {
        $roomId = (int) $room;
        $actor = $uidOf($r, 'identity');
        if (! ($isOwner($roomId, $actor) || $isAdmin($roomId, $actor))) return response()->json(['message' => 'Only the host or an admin can approve.'], 403);
        $row = \Illuminate\Support\Facades\Cache::get('agora_req_' . (int) $req);
        if (! $row) return response()->json(['message' => 'Request not found.'], 404);
        $seat = $seatUser($roomId, (int) $row['identity'], null);
        if ($seat === null) return response()->json(['message' => 'No seat available.'], 409);
        \Illuminate\Support\Facades\Cache::forget('agora_req_' . (int) $req);
        $list = array_values(array_filter((array) \Illuminate\Support\Facades\Cache::get('agora_req_list_' . $roomId, []), fn ($x) => (int) $x['id'] !== (int) $req));
        \Illuminate\Support\Facades\Cache::put('agora_req_list_' . $roomId, $list, 3600);
        $grid = $snapshot($roomId)->getData(true);
        $pushLiveKit($roomId, array_merge(['type' => '_seat_update'], $grid));
        $pushLiveKit($roomId, ['type' => '_speaker_request_approved', 'request_id' => (int) $req, 'identity' => (string) $row['identity'], 'seat_index' => $seat], [(int) $row['identity']]);
        return response()->json(array_merge($grid, ['state' => $grid, 'request_id' => (int) $req, 'seat_index' => $seat]));
    });
    Route::post('{room}/speakers/requests/{req}/reject', function (\Illuminate\Http\Request $r, $room, $req) use ($uidOf, $isOwner, $isAdmin, $pushLiveKit) {
        $roomId = (int) $room;
        $actor = $uidOf($r, 'identity');
        if (! ($isOwner($roomId, $actor) || $isAdmin($roomId, $actor))) return response()->json(['message' => 'Only the host or an admin can reject.'], 403);
        $row = \Illuminate\Support\Facades\Cache::get('agora_req_' . (int) $req);
        \Illuminate\Support\Facades\Cache::forget('agora_req_' . (int) $req);
        if ($row) $pushLiveKit($roomId, ['type' => '_speaker_request_rejected', 'request_id' => (int) $req, 'identity' => (string) $row['identity']], [(int) $row['identity']]);
        return response()->json(['request_id' => (int) $req, 'rejected' => true]);
    });

});

// ── Endpoint admin room versi app (modul VoiceRooms nonaktif) ───────────────
// Aplikasi memanggil POST /api/rooms/add_admin_to_room, remove_admin,
// update_admin_permissions, admins, kick_out_of_room. Semua dilayani di atas
// tabel room_administrators + LiveKit (bukan UTD Stream).
Route::middleware(['api', 'auth:sanctum'])->prefix('api/rooms')->group(function () {
    $lk = function (int $roomId, array $payload, ?array $to = null): void {
        try {
            $key = (string) (config('livekit.api_key') ?: env('LIVEKIT_API_KEY', '')); $sec = (string) (config('livekit.api_secret') ?: env('LIVEKIT_API_SECRET', ''));
            $base = rtrim((string) (config('livekit.internal_url') ?: env('LIVEKIT_INTERNAL_URL', 'http://livekit:7880')), '/');
            if ($key === '' || $sec === '') return;
            $b64 = fn ($d) => rtrim(strtr(base64_encode(json_encode($d)), '+/', '-_'), '=');
            $now = time();
            $jwt = $b64(['alg' => 'HS256', 'typ' => 'JWT']) . '.' . $b64(['iss' => $key, 'sub' => $key, 'nbf' => $now - 10, 'exp' => $now + 300, 'video' => ['roomAdmin' => true, 'room' => 'room_' . $roomId]]);
            $jwt .= '.' . rtrim(strtr(base64_encode(hash_hmac('sha256', $jwt, $sec, true)), '+/', '-_'), '=');
            \Illuminate\Support\Facades\Http::withHeaders(['Authorization' => 'Bearer ' . $jwt])->acceptJson()->timeout(1)->connectTimeout(1)
                ->post($base . '/twirp/livekit.RoomService/SendData', array_filter([
                    'room' => 'room_' . $roomId,
                    'data' => base64_encode(json_encode($payload)),
                    'kind' => 'RELIABLE',
                    'destination_identities' => $to ? array_values(array_map('strval', $to)) : null,
                ], fn ($v) => $v !== null));
        } catch (\Throwable $e) {}
    };
    $ok = fn ($msg, $data = null) => response()->json(['success' => true, 'message' => $msg, 'data' => $data, 'paginates' => null, 'ok' => true]);
    $fail = fn ($msg, $code = 400) => response()->json(['success' => false, 'message' => $msg, 'data' => null, 'paginates' => null, 'ok' => false], $code);
    $owner = function (int $roomId) {
        $row = \Illuminate\Support\Facades\DB::table('rooms')->where('id', $roomId)->first();
        return $row ? (int) $row->uid : 0;
    };
    $adminsOf = fn (int $roomId) => \Illuminate\Support\Facades\DB::table('room_administrators as a')
        ->leftJoin('users as u', 'u.id', '=', 'a.user_id')->where('a.room_id', $roomId)
        ->get(['a.user_id', 'a.permissions', 'u.name'])->map(fn ($x) => [
            'id' => (int) $x->user_id, 'user_id' => (int) $x->user_id, 'name' => (string) ($x->name ?? ''),
            'permissions' => json_decode((string) $x->permissions, true) ?: [],
        ])->values()->all();

    Route::post('add_admin_to_room', function (\Illuminate\Http\Request $r) use ($lk, $ok, $fail, $owner, $adminsOf) {
        $roomId = (int) $r->input('room_id'); $uid = (int) $r->input('user_id');
        if (! $roomId || ! $uid) return $fail('invalid data', 422);
        if ($owner($roomId) !== (int) $r->user()->id) return $fail('you do not have permission', 403);
        $perms = is_array($r->input('permissions')) ? array_values(array_filter($r->input('permissions'), 'is_string')) : ['mute', 'kick', 'seat'];
        $db = \Illuminate\Support\Facades\DB::table('room_administrators');
        if (! $db->where('room_id', $roomId)->where('user_id', $uid)->exists()) {
            $db->insert(['room_id' => $roomId, 'user_id' => $uid, 'permissions' => json_encode($perms), 'assigned_by' => (int) $r->user()->id, 'assigned_at' => now(), 'created_at' => now(), 'updated_at' => now()]);
        } else {
            $db->where('room_id', $roomId)->where('user_id', $uid)->update(['permissions' => json_encode($perms), 'updated_at' => now()]);
        }
        $lk($roomId, ['type' => '_role_change', 'identity' => (string) $uid, 'role' => 'admin', 'previous_role' => 'audience']);
        $lk($roomId, ['type' => 'updateAdmins', 'admins' => array_map(fn ($a) => $a['user_id'], $adminsOf($roomId))]);
        return $ok('Set administrator successfully', $adminsOf($roomId));
    });

    Route::post('remove_admin', function (\Illuminate\Http\Request $r) use ($lk, $ok, $fail, $owner, $adminsOf) {
        $roomId = (int) $r->input('room_id'); $uid = (int) $r->input('user_id');
        if ($owner($roomId) !== (int) $r->user()->id) return $fail('you do not have permission', 403);
        \Illuminate\Support\Facades\DB::table('room_administrators')->where('room_id', $roomId)->where('user_id', $uid)->delete();
        $lk($roomId, ['type' => '_role_change', 'identity' => (string) $uid, 'role' => 'audience', 'previous_role' => 'admin']);
        return $ok('Removed administrator', $adminsOf($roomId));
    });

    Route::post('update_admin_permissions', function (\Illuminate\Http\Request $r) use ($ok, $fail, $owner, $adminsOf, $lk) {
        $roomId = (int) $r->input('room_id'); $uid = (int) $r->input('user_id');
        if ($owner($roomId) !== (int) $r->user()->id) return $fail('you do not have permission', 403);
        $perms = is_array($r->input('permissions')) ? array_values(array_filter($r->input('permissions'), 'is_string')) : [];
        \Illuminate\Support\Facades\DB::table('room_administrators')->where('room_id', $roomId)->where('user_id', $uid)->update(['permissions' => json_encode($perms), 'updated_at' => now()]);
        return $ok('Permissions updated', $adminsOf($roomId));
    });

    Route::post('admins', function (\Illuminate\Http\Request $r) use ($ok, $adminsOf) {
        return $ok('ok', $adminsOf((int) $r->input('room_id')));
    });

    Route::post('kick_out_of_room', function (\Illuminate\Http\Request $r) use ($ok, $fail, $owner, $lk) {
        $roomId = (int) $r->input('room_id'); $uid = (int) $r->input('user_id');
        if ($owner($roomId) !== (int) $r->user()->id) return $fail('you do not have permission', 403);
        \Illuminate\Support\Facades\DB::table('room_microphones')->where('room_id', $roomId)->where('user_id', $uid)->delete();
        $lk($roomId, ['type' => '_removed', 'identity' => (string) $uid, 'reason' => 'kicked'], [(string) $uid]);
        return $ok('kicked', ['user_id' => $uid]);
    });
});
