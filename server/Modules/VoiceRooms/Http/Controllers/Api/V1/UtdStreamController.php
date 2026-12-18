<?php

namespace Modules\VoiceRooms\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use Illuminate\Http\Request;

class UtdStreamController extends Controller
{
    public function agoraToken(Request $request)
    {
        $appId = '';
        $appCertificate = '';
        try {
            $agoraRow = \Illuminate\Support\Facades\DB::table('agora_settings')->where('id', 1)->first();
            if ($agoraRow && $agoraRow->enabled) {
                $appId = $agoraRow->app_id;
                $appCertificate = $agoraRow->certificate;
            }
        } catch (\Exception $e) {}

        if (empty($appId) || empty($appCertificate)) {
            return response()->json(['success' => false, 'message' => 'Agora belum disetel atau nonaktif'], 400);
        }

        $channelName = (string) $request->input('channel', '');
        $uid = (int) auth()->id();
        $role = \RtcTokenBuilder2::ROLE_PUBLISHER;
        $expireTimeInSeconds = 86400; // 24 jam
        $currentTimestamp = now()->getTimestamp();
        $privilegeExpiredTs = $currentTimestamp + $expireTimeInSeconds;

        $token = \RtcTokenBuilder2::buildTokenWithUid($appId, $appCertificate, $channelName, $uid, $role, $privilegeExpiredTs, $privilegeExpiredTs);

        return response()->json([
            'success' => true,
            'app_id' => $appId,
            'token' => $token,
            'uid' => $uid,
            'channel' => $channelName
        ]);
    }

    /**
     * Machine-readable refusal code the app branches on. The client reads THIS,
     * never the message — the message is translated and reworded, the code is
     * the contract.
     */
    public const REFUSAL_USER_BANNED = 'user_banned';

    public function token(Request $request)
    {
        StreamTokenRequest::validate($request);

        return app(StreamTokenMinter::class)->mint($request);
    }
}
