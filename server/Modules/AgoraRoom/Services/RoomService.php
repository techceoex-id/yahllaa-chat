<?php

namespace Modules\AgoraRoom\Services;

use App\Support\Agora\RtcTokenBuilder2;
use Illuminate\Support\Facades\DB;
use Symfony\Component\HttpKernel\Exception\HttpException;

/**
 * Otoritas room versi kita sendiri: kursi, mute, kick, admin.
 * Semua data memakai tabel yang sudah ada (rooms, room_microphones,
 * room_administrators, room_blacklist) supaya modul rilis tidak disentuh.
 *
 * status di room_microphones: 1 = duduk dan mic hidup, 2 = duduk tapi mute.
 */
class RoomService
{
    public function room(int $roomId): object
    {
        $room = DB::table('rooms')->where('id', $roomId)->first();
        if (! $room) {
            throw new HttpException(404, 'Room tidak ditemukan.');
        }

        return $room;
    }

    public function isOwner(object $room, int $userId): bool
    {
        return (int) ($room->uid ?? 0) === $userId;
    }

    public function isAdmin(int $roomId, int $userId): bool
    {
        return DB::table('room_administrators')
            ->where('room_id', $roomId)
            ->where('user_id', $userId)
            ->exists();
    }

    public function canModerate(object $room, int $userId): bool
    {
        return $this->isOwner($room, $userId) || $this->isAdmin((int) $room->id, $userId);
    }

    public function isBanned(int $roomId, int $userId): bool
    {
        $now = now();

        $blocked = DB::table('room_blacklist')
            ->where('room_id', $roomId)
            ->where('user_id', $userId)
            ->where('is_active', 1)
            ->where(function ($q) use ($now) {
                $q->whereNull('expires_at')->orWhere('expires_at', '>', $now);
            })
            ->exists();

        if ($blocked) {
            return true;
        }

        return DB::table('bans_rooms')
            ->where('room_id', $roomId)
            ->whereNull('lifted_at')
            ->where('created_at', '>', $now->copy()->subSeconds((int) DB::table('bans_rooms')->where('room_id', $roomId)->whereNull('lifted_at')->max('duration') ?: 0))
            ->exists();
    }

    public function ensureUserExists(int $userId): void
    {
        if (! DB::table('users')->where('id', $userId)->exists()) {
            throw new HttpException(404, 'User itu tidak ada.');
        }
    }

    public function seatCount(object $room): int
    {
        $count = (int) ($room->microphone ?? 0);

        return $count > 0 ? $count : 9;
    }

    public function seatOf(int $roomId, int $userId): ?object
    {
        return DB::table('room_microphones')
            ->where('room_id', $roomId)
            ->where('user_id', $userId)
            ->first();
    }

    public function seats(int $roomId): array
    {
        $rows = DB::table('room_microphones as m')
            ->leftJoin('users as u', 'u.id', '=', 'm.user_id')
            ->where('m.room_id', $roomId)
            ->orderBy('m.position')
            ->get(['m.position', 'm.user_id', 'm.status', 'u.name']);

        return $rows->map(fn ($r) => [
            'position' => (int) $r->position,
            'user_id' => (int) $r->user_id,
            'name' => (string) ($r->name ?? ''),
            'muted' => (int) $r->status === 2,
        ])->all();
    }

    public function state(object $room, int $userId): array
    {
        return [
            'room' => [
                'id' => (int) $room->id,
                'name' => (string) ($room->room_name ?? ''),
                'seats' => $this->seatCount($room),
            ],
            'me' => [
                'user_id' => $userId,
                'owner' => $this->isOwner($room, $userId),
                'admin' => $this->isAdmin((int) $room->id, $userId),
                'seated' => (bool) $this->seatOf((int) $room->id, $userId),
            ],
            'seats' => $this->seats((int) $room->id),
            'admins' => DB::table('room_administrators')->where('room_id', $room->id)->pluck('user_id')->map(fn ($v) => (int) $v)->all(),
        ];
    }

    public function take(object $room, int $userId, int $position): array
    {
        $roomId = (int) $room->id;

        if ($this->isBanned($roomId, $userId)) {
            throw new HttpException(403, 'Kamu diblokir dari room ini.');
        }
        if ($position < 1 || $position > $this->seatCount($room)) {
            throw new HttpException(422, 'Nomor kursi di luar jangkauan.');
        }

        $current = $this->seatOf($roomId, $userId);
        $holder = DB::table('room_microphones')->where('room_id', $roomId)->where('position', $position)->first();

        if ($holder && (int) $holder->user_id !== $userId) {
            throw new HttpException(409, 'Kursi itu sudah dipakai.');
        }

        DB::transaction(function () use ($roomId, $userId, $position, $current) {
            if ($current) {
                DB::table('room_microphones')->where('id', $current->id)->update([
                    'position' => $position, 'status' => 1, 'updated_at' => now(),
                ]);
            } else {
                DB::table('room_microphones')->insert([
                    'room_id' => $roomId, 'user_id' => $userId, 'position' => $position,
                    'status' => 1, 'created_at' => now(), 'updated_at' => now(),
                ]);
            }
        });

        return $this->state($room, $userId);
    }

    public function leave(object $room, int $userId): array
    {
        DB::table('room_microphones')->where('room_id', $room->id)->where('user_id', $userId)->delete();

        return $this->state($room, $userId);
    }

    public function move(object $room, int $userId, int $position): array
    {
        if (! $this->seatOf((int) $room->id, $userId)) {
            throw new HttpException(409, 'Kamu belum duduk di kursi mana pun.');
        }

        return $this->take($room, $userId, $position);
    }

    public function mute(object $room, int $actorId, int $targetId, bool $muted): array
    {
        if (! $this->canModerate($room, $actorId)) {
            throw new HttpException(403, 'Hanya owner atau admin room yang bisa mute.');
        }

        $seat = $this->seatOf((int) $room->id, $targetId);
        if (! $seat) {
            throw new HttpException(404, 'User itu tidak sedang di kursi.');
        }

        DB::table('room_microphones')->where('id', $seat->id)->update([
            'status' => $muted ? 2 : 1, 'updated_at' => now(),
        ]);

        return $this->state($room, $actorId);
    }

    public function kick(object $room, int $actorId, int $targetId, int $seconds = 600): array
    {
        $this->ensureUserExists($targetId);
        if (! $this->canModerate($room, $actorId)) {
            throw new HttpException(403, 'Hanya owner atau admin room yang bisa menendang.');
        }
        if ($this->isOwner($room, $targetId)) {
            throw new HttpException(403, 'Owner room tidak bisa ditendang.');
        }

        DB::table('room_microphones')->where('room_id', $room->id)->where('user_id', $targetId)->delete();

        DB::table('room_blacklist')->insert([
            'room_id' => (int) $room->id,
            'user_id' => $targetId,
            'banned_by' => $actorId,
            'banned_at' => now(),
            'duration_seconds' => $seconds,
            'expires_at' => now()->addSeconds($seconds),
            'reason' => 'kick',
            'is_active' => 1,
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        return array_merge($this->state($room, $actorId), ['kicked' => $targetId, 'until_seconds' => $seconds]);
    }

    public function addAdmin(object $room, int $actorId, int $targetId): array
    {
        $this->ensureUserExists($targetId);
        if (! $this->isOwner($room, $actorId)) {
            throw new HttpException(403, 'Hanya owner room yang bisa mengangkat admin.');
        }
        if (DB::table('room_administrators')->where('room_id', $room->id)->where('user_id', $targetId)->exists()) {
            return $this->state($room, $actorId);
        }

        DB::table('room_administrators')->insert([
            'room_id' => (int) $room->id,
            'user_id' => $targetId,
            'permissions' => json_encode(['mute', 'kick', 'seat']),
            'assigned_by' => $actorId,
            'assigned_at' => now(),
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        return $this->state($room, $actorId);
    }

    public function removeAdmin(object $room, int $actorId, int $targetId): array
    {
        if (! $this->isOwner($room, $actorId)) {
            throw new HttpException(403, 'Hanya owner room yang bisa mencabut admin.');
        }

        DB::table('room_administrators')->where('room_id', $room->id)->where('user_id', $targetId)->delete();

        return $this->state($room, $actorId);
    }

    public function token(object $room, int $userId): array
    {
        $row = DB::table('agora_settings')->where('id', 1)->first();
        if (! $row || (int) $row->enabled !== 1 || empty($row->app_id) || empty($row->certificate)) {
            throw new HttpException(503, 'Agora belum diaktifkan di panel.');
        }

        $seat = $this->seatOf((int) $room->id, $userId);
        $muted = $seat && (int) $seat->status === 2;
        $role = ($seat && ! $muted) ? RtcTokenBuilder2::ROLE_PUBLISHER : RtcTokenBuilder2::ROLE_SUBSCRIBER;
        $channel = 'room_' . $room->id;
        $expire = 3600;

        return [
            'app_id' => (string) $row->app_id,
            'channel' => $channel,
            'uid' => $userId,
            'role' => $role === RtcTokenBuilder2::ROLE_PUBLISHER ? 'publisher' : 'subscriber',
            'token' => RtcTokenBuilder2::buildTokenWithUid(
                (string) $row->app_id,
                (string) $row->certificate,
                $channel,
                $userId,
                $role,
                $expire,
                $expire
            ),
            'expires_in' => $expire,
        ];
    }
}
