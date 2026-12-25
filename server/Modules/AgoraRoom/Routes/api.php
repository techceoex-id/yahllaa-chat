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
        $key  = (string) env('LIVEKIT_API_KEY', '');
        $sec  = (string) env('LIVEKIT_API_SECRET', '');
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
            'url' => (string) env('LIVEKIT_URL', 'wss://livekit.yahllaachat.my.id'),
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
    $key  = (string) env('LIVEKIT_API_KEY', '');
    $sec  = (string) env('LIVEKIT_API_SECRET', '');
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
        'url' => (string) env('LIVEKIT_URL', 'wss://livekit.yahllaachat.my.id'),
        'ws_url' => (string) env('LIVEKIT_URL', 'wss://livekit.yahllaachat.my.id'),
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
            'mode_id' => null,
            'seats' => $seats,
            'requests' => [],
            'rev' => $rev,
        ];
        return response()->json($grid);
    };

    // Kirim pesan data LiveKit (mis. _seat_update) ke semua penghuni room.
    $pushLiveKit = function (int $roomId, array $payload): void {
        try {
            $key = (string) env('LIVEKIT_API_KEY', '');
            $sec = (string) env('LIVEKIT_API_SECRET', '');
            $base = rtrim((string) env('LIVEKIT_INTERNAL_URL', 'http://livekit:7880'), '/');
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
                ->post($base . '/twirp/livekit.RoomService/SendData', [
                    'room' => $roomName,
                    'data' => base64_encode(json_encode($payload)),
                    'kind' => 'RELIABLE',
                ]);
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

    Route::post('{room}/seats/{seat}/kick', function ($room, $seat) use ($snapshot, $mutated) {
        \Illuminate\Support\Facades\DB::table('room_microphones')
            ->where('room_id', (int) $room)->where('position', (int) $seat)->delete();
        return $mutated((int) $room, $snapshot);
    });

    Route::post('{room}/seats/move', function (\Illuminate\Http\Request $r, $room) use ($snapshot, $mutated) {
        // Kit mengirim {"identity": ..., "target_seat": n}; terima juga to/position.
        $to = (int) ($r->input('target_seat') ?? $r->input('to') ?? $r->input('position') ?? 0);
        $roomId = (int) $room;
        $uid = (int) explode('-', (string) ($r->input('identity') ?: ($r->user()->id ?? 0)))[0];
        $db = \Illuminate\Support\Facades\DB::table('room_microphones');
        $mine = (clone $db)->where('room_id', $roomId)->where('user_id', $uid)->first();
        if (! $mine) {
            return response()->json(['message' => 'Belum duduk di kursi.'], 409);
        }
        $lockedSeats = (array) \Illuminate\Support\Facades\Cache::get('agora_room_locked_' . $roomId, []);
        if (in_array($to, $lockedSeats, true)) {
            return response()->json(['message' => 'Kursi itu dikunci.'], 409);
        }
        $holder = (clone $db)->where('room_id', $roomId)->where('position', $to)->first();
        if ($holder && (int) $holder->user_id !== $uid) {
            return response()->json(['message' => 'Kursi itu sudah dipakai.'], 409);
        }
        (clone $db)->where('id', $mine->id)->update(['position' => $to, 'status' => 1, 'updated_at' => now()]);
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
    foreach (['reassert', 'setup'] as $noop) {
        Route::post('{room}/seats/' . $noop, function ($room) use ($snapshot) { return $snapshot((int) $room); });
        Route::post('{room}/seats/{seat}/' . $noop, function ($room) use ($snapshot) { return $snapshot((int) $room); });
    }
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
