<?php

namespace App\Http\Controllers\Api\V1;

use App\Support\Agora\RtcTokenBuilder2;
use App\Support\Agora\RtmTokenBuilder2;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

/**
 * Token Agora: RTC untuk suara, RTM untuk kanal frame (banner dan gift khasbck).
 * App ID dan App Certificate dibaca dari tabel agora_settings yang diisi lewat
 * panel /admin/agora, jadi ganti akun Agora tidak perlu build app.
 */
class AgoraTokenController
{
    private function settings()
    {
        $row = DB::table('agora_settings')->where('id', 1)->first();

        if (! $row || (int) $row->enabled !== 1 || empty($row->app_id) || empty($row->certificate)) {
            return null;
        }

        return $row;
    }

    private function expireOf(Request $request): int
    {
        $expire = (int) $request->input('expire', 3600);

        return ($expire < 60 || $expire > 86400) ? 3600 : $expire;
    }

    /** Token RTC: masuk kanal suara. */
    public function token(Request $request)
    {
        $row = $this->settings();
        if (! $row) {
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
        $expire = $this->expireOf($request);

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
            return response()->json(['error' => 'gagal membuat token rtc: ' . $e->getMessage()], 500);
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

    /** Token RTM: kanal pesan untuk frame khasbck dan gift. */
    public function rtmToken(Request $request)
    {
        $row = $this->settings();
        if (! $row) {
            return response()->json(['error' => 'agora belum diaktifkan di panel'], 503);
        }

        $user = $request->user();
        $account = trim((string) $request->input('account', ''));
        if ($account === '') {
            $account = 'u' . ($user ? $user->id : 'guest');
        }
        $expire = $this->expireOf($request);

        try {
            $token = RtmTokenBuilder2::buildToken((string) $row->app_id, (string) $row->certificate, $account, $expire);
        } catch (\Throwable $e) {
            return response()->json(['error' => 'gagal membuat token rtm: ' . $e->getMessage()], 500);
        }

        return response()->json([
            'appId' => (string) $row->app_id,
            'account' => $account,
            'token' => $token,
            'expiresIn' => $expire,
        ]);
    }
}
