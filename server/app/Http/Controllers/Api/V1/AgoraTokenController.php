<?php

namespace App\Http\Controllers\Api\V1;

use App\Support\Agora\RtcTokenBuilder2;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

/**
 * Token RTC Agora. App ID dan App Certificate dibaca dari tabel agora_settings
 * yang diisi lewat panel /admin/agora, jadi ganti akun Agora tidak perlu build app.
 */
class AgoraTokenController
{
    public function token(Request $request)
    {
        $row = DB::table('agora_settings')->where('id', 1)->first();

        if (! $row || (int) $row->enabled !== 1 || empty($row->app_id) || empty($row->certificate)) {
            return response()->json(['error' => 'agora belum diaktifkan di panel'], 503);
        }

        $user = $request->user();
        $channel = trim((string) $request->input('channel', ''));
        if ($channel === '') {
            $channel = 'room_' . ($user ? $user->id : 'guest');
        }

        $uid = (int) ($request->input('uid') ?: ($user ? $user->id : 0));
        $role = ((int) $request->input('role', RtcTokenBuilder2::ROLE_PUBLISHER) === RtcTokenBuilder2::ROLE_SUBSCRIBER)
            ? RtcTokenBuilder2::ROLE_SUBSCRIBER
            : RtcTokenBuilder2::ROLE_PUBLISHER;

        $expire = (int) $request->input('expire', 3600);
        if ($expire < 60 || $expire > 86400) {
            $expire = 3600;
        }

        try {
            $token = RtcTokenBuilder2::buildTokenWithUid(
                (string) $row->app_id,
                (string) $row->certificate,
                $channel,
                $uid,
                $role,
                $expire,
                $expire
            );
        } catch (\Throwable $e) {
            return response()->json(['error' => 'gagal membuat token: ' . $e->getMessage()], 500);
        }

        return response()->json([
            'appId' => (string) $row->app_id,
            'channel' => $channel,
            'uid' => $uid,
            'role' => $role,
            'token' => $token,
            'expiresIn' => $expire,
        ]);
    }
}
