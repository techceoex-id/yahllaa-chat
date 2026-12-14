<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;

/**
 * Kick protection (VIP privilege 9) for the mic path: the room's kick endpoint already asks the VIP, the mic one never did,
 * and the mic service belongs to the signed VoiceRooms module (editing it disables the module and empties the Party tab).
 * The guard therefore lives here, outside every module, and answers the same refusal the room kick gives.
 */
class GuardKickProtection
{
    /** the mic endpoints that remove somebody from a seat, and the body keys the app has used for the target */
    private const PATHS = ['kick_microphone', 'kick_out_of_room'];

    private const KEYS = ['user_id', 'mic_user_id', 'to_uid', 'target_id', 'black_id', 'uid'];

    public function handle(Request $request, Closure $next)
    {
        if (! $request->isMethod('post')) {
            return $next($request);
        }

        $path = $request->path();
        $guarded = false;
        foreach (self::PATHS as $needle) {
            if (str_contains($path, $needle)) {
                $guarded = true;
                break;
            }
        }
        if (! $guarded) {
            return $next($request);
        }

        $target = 0;
        foreach (self::KEYS as $key) {
            $value = (int) $request->input($key, 0);
            if ($value > 0) {
                $target = $value;
                break;
            }
        }
        $me = (int) (optional($request->user())->id ?? 0);
        if ($target <= 0 || $target === $me) {
            return $next($request);
        }

        try {
            if (\Modules\VoiceRooms\Support\VipRoomPrivileges::kickProtected($target)) {
                return response()->json([
                    'status' => false,
                    'message' => 'cant kick this user',
                    'data' => null,
                ], 422);
            }
        } catch (\Throwable $e) {
            // a server without the rooms feature has nobody protected; the request goes on as before
        }

        return $next($request);
    }
}
