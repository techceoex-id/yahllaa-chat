<?php

declare(strict_types=1);

namespace Modules\AgoraRoom\Services;

use Illuminate\Support\Facades\Http;

/**
 * Reads who is actually connected to a room on the self-hosted LiveKit server (RoomService/Twirp, server JWT).
 * Used to clear stale mic seats (users who closed the app or lost connection without pressing leave).
 */
final class LiveKitPresence
{
    public static function enabled(): bool
    {
        return (string) env('LIVEKIT_API_KEY', '') !== '' && (string) env('LIVEKIT_API_SECRET', '') !== '';
    }

    private static function base(): string
    {
        return rtrim((string) env('LIVEKIT_INTERNAL_URL', 'http://livekit:7880'), '/');
    }

    private static function jwt(array $video): string
    {
        $key = (string) env('LIVEKIT_API_KEY', '');
        $sec = (string) env('LIVEKIT_API_SECRET', '');
        $b64 = fn ($d) => rtrim(strtr(base64_encode(json_encode($d)), '+/', '-_'), '=');
        $now = time();
        $h = $b64(['alg' => 'HS256', 'typ' => 'JWT']);
        $p = $b64(['iss' => $key, 'sub' => $key, 'nbf' => $now - 10, 'exp' => $now + 120, 'video' => $video]);

        return $h . '.' . $p . '.' . rtrim(strtr(base64_encode(hash_hmac('sha256', $h . '.' . $p, $sec, true)), '+/', '-_'), '=');
    }

    /** @return list<string>|null identities in the room, null when LiveKit could not be read */
    public static function participants(int $roomId): ?array
    {
        if (! self::enabled()) {
            return null;
        }
        $roomName = 'room_' . $roomId;
        try {
            $res = Http::withHeaders(['Authorization' => 'Bearer ' . self::jwt(['room' => $roomName, 'roomAdmin' => true])])
                ->acceptJson()->timeout(2)->connectTimeout(1)
                ->post(self::base() . '/twirp/livekit.RoomService/ListParticipants', ['room' => $roomName]);
            if (! $res->successful()) {
                return null;
            }
            $ids = [];
            foreach ((array) ($res->json('participants') ?? []) as $p) {
                if (isset($p['identity']) && $p['identity'] !== '') {
                    $ids[] = (string) $p['identity'];
                }
            }

            return $ids;
        } catch (\Throwable $e) {
            return null;
        }
    }

    public static function isPresent(int $roomId, int $userId): ?bool
    {
        $ids = self::participants($roomId);
        if ($ids === null) {
            return null;
        }
        foreach ($ids as $id) {
            if ((int) explode('-', $id)[0] === $userId) {
                return true;
            }
        }

        return false;
    }
}
