<?php

namespace Modules\VoiceRooms\Console\Commands;

use Modules\VoiceRooms\Entities\Room;
use Modules\VoiceRooms\Domain\Services\RoomOccupancyReconciler;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;

/**
 * Reconcile local room occupancy against the authoritative UTD Stream
 * live participant list.
 *
 * Pulls every active room from the ListRooms server API in a single call,
 * maps each UTD Stream room_name to a local rooms row, reconciles room_visitors so
 * the local rows match the live participant identities, sets is_live=1 for
 * active (non-audio) rooms, and sets is_live=0 / clears visitors for rooms that
 * are no longer in the active set (this also fixes the stale is_live rows left
 * behind when an owner disconnected without a clean room_logout).
 *
 * Idempotent and safe to run every ~45s.
 */
class SyncRoomOccupancy extends Command
{

    protected $signature = 'rooms:sync-occupancy';

    protected $description = 'Reconcile room_visitors and is_live against the live UTD Stream participant list';

    public function handle(RoomOccupancyReconciler $reconciler): int
    {
        if ($this->livekitEnabled()) {
            return $this->handleLiveKit($reconciler);
        }

        $rooms = $this->normalizeRooms(app(\Modules\VoiceRooms\Contracts\StreamEngine::class)->listRooms());

        if ($rooms === null) {
            // listRooms() already logged the transport error. Do NOT deactivate
            // anything on a failed/empty fetch — that would wipe live rooms.
            $this->warn('ListRooms returned no usable data; skipping this cycle.');
            return self::SUCCESS;
        }

        $activeRoomIds = [];
        $reconciled = 0;

        foreach ($rooms as $liveRoom) {
            // ListRooms returns the room name under `room_name` (the webhook
            // payload uses `name`); accept either.
            $roomName = $liveRoom['room_name'] ?? $liveRoom['name'] ?? null;
            $room = $reconciler->resolveRoom($roomName);

            if (! $room) {
                // UTD Stream room with no matching internal room (e.g. a call room).
                continue;
            }

            $participants = $this->resolveParticipants($liveRoom, $roomName);
            $identities = $this->pluckIdentities($participants);

            $reconciler->reconcileRoomVisitors($room, $identities);

            $activeRoomIds[$room->id] = true;
            $reconciled++;
        }

        $deactivated = $this->deactivateStaleRooms($reconciler, array_keys($activeRoomIds));

        $cleared = $this->clearStaleNowRoomMarkers();

        $this->info("Occupancy sync: {$reconciled} active rooms reconciled, {$deactivated} stale rooms deactivated, {$cleared} stale now_room markers cleared.");

        return self::SUCCESS;
    }

    private function livekitEnabled(): bool
    {
        // config() first: env() is empty once the config is cached (which it is in production), and an empty
        // key here silently dropped this command onto the UTD Stream path, where an empty room list wiped
        // room_visitors every 30s -- the visitor count on every room card read 0 while people were inside.
        return $this->livekitKey() !== '' && $this->livekitSecret() !== '';
    }

    private function livekitKey(): string
    {
        return (string) (config('livekit.api_key') ?: env('LIVEKIT_API_KEY', ''));
    }

    private function livekitSecret(): string
    {
        return (string) (config('livekit.api_secret') ?: env('LIVEKIT_API_SECRET', ''));
    }

    /**
     * LiveKit-based occupancy sync (rooms run on self-hosted LiveKit now):
     * LiveKit is the authoritative participant list; room names are "room_<id>".
     */
    private function handleLiveKit(RoomOccupancyReconciler $reconciler): int
    {
        $rooms = $this->livekitRooms();

        if ($rooms === null) {
            $this->warn('LiveKit ListRooms/ListParticipants failed; skipping this cycle.');
            return self::SUCCESS;
        }

        $activeRoomIds = [];
        $reconciled = 0;

        foreach ($rooms as $liveRoom) {
            $roomName = (string) ($liveRoom['name'] ?? '');
            $numeric = preg_match('/^room_([1-9][0-9]*)$/', $roomName, $m) ? $m[1] : $roomName;
            $room = $reconciler->resolveRoom($numeric);

            if (! $room) {
                continue;
            }

            $identities = $liveRoom['identities'] ?? [];
            $reconciler->reconcileRoomVisitors($room, $identities);

            if (! empty($identities)) {
                $activeRoomIds[$room->id] = true;
            }
            $reconciled++;
        }

        $seatsCleared = $this->reconcileSeats($rooms);

        $deactivated = $this->deactivateStaleRooms($reconciler, array_keys($activeRoomIds));
        $cleared = $this->clearStaleNowRoomMarkers();

        $this->info("Occupancy sync (LiveKit): {$reconciled} active rooms reconciled, {$seatsCleared} stale seats cleared, {$deactivated} stale rooms deactivated, {$cleared} stale now_room markers cleared.");

        return self::SUCCESS;
    }

    /**
     * Seat rows (room_microphones) of users who are no longer connected to the LiveKit room.
     * A row younger than GRACE seconds is kept (the user may still be connecting right after taking a seat).
     * Rooms that have seat rows but no LiveKit session at all are cleaned once the rows are past the grace.
     */
    private function reconcileSeats(array $liveRooms): int
    {
        $grace = now()->subSeconds(90);
        $cleared = 0;

        $presentByRoom = [];
        foreach ($liveRooms as $liveRoom) {
            $name = (string) ($liveRoom['name'] ?? '');
            if (preg_match('/^room_(\d+)$/', $name, $m)) {
                $ids = [];
                foreach (($liveRoom['identities'] ?? []) as $id) {
                    $ids[] = (int) explode('-', (string) $id)[0];
                }
                $presentByRoom[(int) $m[1]] = $ids;
            }
        }

        $roomIds = DB::table('room_microphones')->distinct()->pluck('room_id')->map(fn ($v) => (int) $v)->all();
        foreach ($roomIds as $roomId) {
            $present = $presentByRoom[$roomId] ?? [];
            $rows = DB::table('room_microphones')->where('room_id', $roomId)->get(['id', 'user_id', 'updated_at']);
            $stale = [];
            foreach ($rows as $row) {
                if (in_array((int) $row->user_id, $present, true)) {
                    continue;
                }
                if ($row->updated_at !== null && $row->updated_at > $grace) {
                    continue;
                }
                $stale[] = $row->id;
            }
            if ($stale !== []) {
                $cleared += DB::table('room_microphones')->whereIn('id', $stale)->delete();
            }
        }

        return $cleared;
    }

    private function livekitBase(): string
    {
        $u = (string) (config('livekit.internal_url') ?: env('LIVEKIT_INTERNAL_URL', ''));
        if ($u === '') {
            $u = 'http://livekit:7880';
        }

        return rtrim($u, '/');
    }

    private function livekitJwt(array $video): string
    {
        $key = $this->livekitKey();
        $sec = $this->livekitSecret();
        $b64u = fn ($s) => rtrim(strtr(base64_encode($s), '+/', '-_'), '=');
        $h = $b64u(json_encode(['alg' => 'HS256', 'typ' => 'JWT']));
        $p = $b64u(json_encode(['iss' => $key, 'nbf' => time() - 10, 'exp' => time() + 60, 'video' => $video]));
        $s = $b64u(hash_hmac('sha256', $h . '.' . $p, $sec, true));

        return $h . '.' . $p . '.' . $s;
    }

    private function livekitPost(string $method, $body, array $video): ?array
    {
        $url = $this->livekitBase() . '/twirp/livekit.RoomService/' . $method;
        $ctx = stream_context_create(['http' => [
            'method' => 'POST',
            'header' => "Content-Type: application/json\r\nAuthorization: Bearer " . $this->livekitJwt($video) . "\r\n",
            'content' => json_encode($body),
            'timeout' => 5,
            'ignore_errors' => true,
        ]]);
        $raw = @file_get_contents($url, false, $ctx);
        if ($raw === false) {
            return null;
        }
        $j = json_decode($raw, true);

        return is_array($j) ? $j : null;
    }

    private function livekitRooms(): ?array
    {
        $res = $this->livekitPost('ListRooms', (object) [], ['roomList' => true]);
        if ($res === null || ! isset($res['rooms']) || ! is_array($res['rooms'])) {
            return null;
        }

        $out = [];
        foreach ($res['rooms'] as $r) {
            $name = (string) ($r['name'] ?? '');
            if ($name === '') {
                continue;
            }
            $identities = [];
            if ((int) ($r['num_participants'] ?? 0) > 0) {
                $pr = $this->livekitPost('ListParticipants', ['room' => $name], ['room' => $name, 'roomAdmin' => true]);
                if ($pr === null || ! isset($pr['participants']) || ! is_array($pr['participants'])) {
                    return null;
                }
                foreach ($pr['participants'] as $p) {
                    // The app mints with the display name as the LiveKit identity and the user id in
                    // metadata, so metadata is the id; a numeric identity (older mints) is one too.
                    $id = null;
                    $meta = $p['metadata'] ?? '';
                    if (is_string($meta) && $meta !== '') {
                        $decoded = json_decode($meta, true);
                        if (is_array($decoded) && isset($decoded['user_id']) && (int) $decoded['user_id'] > 0) {
                            $id = (int) $decoded['user_id'];
                        }
                    }
                    if ($id === null) {
                        $raw = (string) ($p['identity'] ?? '');
                        $id = ctype_digit($raw) && (int) $raw > 0 ? (int) $raw : null;
                    }
                    if ($id !== null) {
                        $identities[] = $id;
                    }
                }
            }
            $out[] = ['name' => $name, 'identities' => $identities];
        }

        return $out;
    }

    /**
     * users.now_room_uid is written on room enter and survives app kills, so
     * it accumulates stale "in a room" markers (37K measured 2026-06-11) that
     * fed a lying تتبع badge. room_visitors is the reconciled truth this
     * command just refreshed — clear the marker for everyone without a
     * presence row. Bounded single UPDATE; runs after reconciliation so a
     * genuinely-present user is never cleared.
     */
    private function clearStaleNowRoomMarkers(): int
    {
        try {
            return DB::table('users')
                ->whereNotNull('now_room_uid')
                ->where('now_room_uid', '!=', 0)
                ->whereNotExists(function ($sub) {
                    $sub->select(DB::raw(1))
                        ->from('room_visitors')
                        ->whereColumn('room_visitors.user_id', 'users.id');
                })
                ->update(['now_room_uid' => null]);
        } catch (\Throwable $e) {
            Log::warning('Failed clearing stale now_room_uid markers', [
                'error' => $e->getMessage(),
            ]);
            return 0;
        }
    }

    /**
     * The ListRooms endpoint returns a JSON array of rooms, but the HTTP layer
     * may wrap it ({ data: [...] } / { rooms: [...] }). Normalise to a plain
     * list, or null when the payload is unusable (transport failure / empty).
     *
     * @return array<int, array>|null
     */
    private function normalizeRooms($response): ?array
    {
        if (! is_array($response)) {
            return null;
        }

        if (isset($response['data']) && is_array($response['data'])) {
            $response = $response['data'];
        } elseif (isset($response['rooms']) && is_array($response['rooms'])) {
            $response = $response['rooms'];
        }

        // A list of room objects is a 0-indexed array of arrays.
        $rooms = array_values(array_filter($response, 'is_array'));

        return $rooms;
    }

    /**
     * Resolve the full live participant list for one UTD Stream room (each element
     * carries identity + published tracks / published_video). Prefer the array
     * inlined in the ListRooms payload; fall back to a per-room GetRoomInfo call
     * only when ListRooms reported occupants but did not inline the list.
     *
     * @return array<int, array>
     */
    private function resolveParticipants(array $liveRoom, ?string $roomName): array
    {
        $participants = $liveRoom['participants'] ?? null;

        if (is_array($participants)) {
            return array_values(array_filter($participants, 'is_array'));
        }

        // ListRooms reports occupancy under `participant_count` (webhook uses
        // `num_participants`); accept either. Participants are not inlined by
        // ListRooms, so fetch them per occupied room via GetRoomInfo.
        $numParticipants = (int) ($liveRoom['participant_count'] ?? $liveRoom['num_participants'] ?? 0);
        if ($numParticipants <= 0 || ! $roomName) {
            return [];
        }

        $info = app(\Modules\VoiceRooms\Contracts\StreamEngine::class)->getRoomInfo($roomName);
        if (! is_array($info)) {
            return [];
        }

        $info = $info['data'] ?? $info;
        $participants = $info['participants'] ?? [];

        return is_array($participants) ? array_values(array_filter($participants, 'is_array')) : [];
    }

    /**
     * @param array<int, array> $participants
     * @return array<int, int|string>
     */
    private function pluckIdentities(array $participants): array
    {
        $identities = [];
        foreach ($participants as $participant) {
            $identity = is_array($participant) ? ($participant['identity'] ?? null) : null;
            if ($identity !== null && $identity !== '') {
                $identities[] = $identity;
            }
        }

        return $identities;
    }

    /**
     * Deactivate every room that currently holds occupancy state locally but is
     * NOT in the active UTD Stream set. Scoped to rooms that have visitors or are
     * flagged live, so the scan stays bounded; writes are chunked.
     *
     * @param array<int> $activeRoomIds
     */
    private function deactivateStaleRooms(RoomOccupancyReconciler $reconciler, array $activeRoomIds): int
    {
        $deactivated = 0;

        Room::query()
            ->select(['id', 'type', 'is_live'])
            ->where(function ($q) {
                $q->where('is_live', true)
                    ->orWhereExists(function ($sub) {
                        $sub->select(DB::raw(1))
                            ->from('room_visitors')
                            ->whereColumn('room_visitors.room_id', 'rooms.id');
                    });
            })
            ->when(! empty($activeRoomIds), fn ($q) => $q->whereNotIn('id', $activeRoomIds))
            ->orderBy('id')
            ->chunkById(500, function ($staleRooms) use ($reconciler, &$deactivated) {
                foreach ($staleRooms as $room) {
                    try {
                        $reconciler->deactivateRoom($room);
                        $deactivated++;
                    } catch (\Throwable $e) {
                        Log::warning('Failed to deactivate stale room during occupancy sync', [
                            'room_id' => $room->id,
                            'error' => $e->getMessage(),
                        ]);
                    }
                }
            });

        return $deactivated;
    }
}
