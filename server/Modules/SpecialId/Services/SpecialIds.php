<?php

declare(strict_types=1);

namespace Modules\SpecialId\Services;

use Illuminate\Support\Carbon;
use Modules\SpecialId\Entities\SpecialIdLog;
use Modules\SpecialId\Entities\SpecialIdOwner;
use Modules\SpecialId\Entities\SpecialIdPlate;
use Modules\SpecialId\Entities\SpecialIdWare;
use Modules\SpecialId\Support\Effects;

/**
 * ID khusus: satu baris special_id_owners per pemilik. Baris yang dipakai (worn) menggantikan nomor user di app,
 * dan app menggambar piringan SVGA milik levelnya DI SAMPING angka ID (bukan di belakang), lalu angkanya sendiri
 * dengan 1-4 warna dan efek dari panel.
 */
final class SpecialIds
{
    /** Baris pemilik yang masih berlaku (belum lewat masanya). */
    private static function liveQuery(int $userId)
    {
        return SpecialIdOwner::query()
            ->where('user_id', $userId)
            ->where(fn ($q) => $q->whereNull('expires_at')->orWhere('expires_at', '>', Carbon::now()));
    }

    /** ID yang sedang dipakai user, siap dipakai app (atau null kalau tidak ada). */
    public static function wornFor(int $userId): ?array
    {
        if ($userId <= 0) {
            return null;
        }

        $row = self::liveQuery($userId)->where('worn', 1)->orderByDesc('id')->first();
        if ($row === null) {
            return null;
        }

        $ware = SpecialIdWare::query()->find($row->ware_id);
        if ($ware === null || (int) $ware->status !== 1) {
            return null;
        }

        return self::shape($row, $ware);
    }

    /** @return array<int,array<string,mixed>> userId => ID yang dipakai (hanya yang punya) */
    public static function held(array $userIds): array
    {
        $out = [];
        foreach (array_unique(array_map('intval', $userIds)) as $id) {
            $worn = self::wornFor($id);
            if ($worn !== null) {
                $out[$id] = $worn;
            }
        }

        return $out;
    }

    /** @return array<string,mixed> */
    private static function shape(SpecialIdOwner $row, SpecialIdWare $ware): array
    {
        $colors = array_values(array_filter([
            $ware->color,
            $ware->color2,
            $ware->color3,
            $ware->color4,
        ], fn ($c) => is_string($c) && trim($c) !== ''));

        $plate = null;
        if ((int) $ware->plate_level > 0) {
            $row2 = SpecialIdPlate::query()->where('level', (int) $ware->plate_level)->first();
            if ($row2 !== null && trim((string) $row2->image) !== '') {
                $plate = [
                    'level' => (int) $row2->level,
                    'url' => self::url((string) $row2->image),
                    'type' => (string) ($row2->image_type ?: 'svga'),
                ];
            }
        }

        return [
            'owner_id' => (int) $row->id,
            'value' => (string) $ware->value,
            'colors' => $colors,
            'effect' => Effects::valid((string) $ware->effect),
            'shine' => [
                'style' => in_array((string) ($ware->shine_style ?? 'sweep'), ['sweep', 'orbit'], true) ? (string) $ware->shine_style : 'sweep',
                'color' => (string) ($ware->shine_color ?: '#FFFFFF'),
                'seconds' => max(1, (int) ($ware->shine_speed ?? 3)),
            ],
            'capsule' => [
                'colors' => array_values(array_filter([$ware->capsule_color, $ware->capsule_color2], fn ($c) => is_string($c) && trim($c) !== '')),
                'radius' => (int) ($ware->capsule_radius ?? 20),
                // ukuran tampilan diatur dari panel: tinggi kolom dan besar angka
                'height' => (int) ($ware->capsule_height ?? 22),
                'number_size' => (int) ($ware->number_size ?? 15),
            ],
            'plate' => $plate,
            'expires_at' => self::iso($row->expires_at),
            'permanent' => $row->expires_at === null,
        ];
    }

    /** Kolom tanggal bisa datang sebagai Carbon atau string mentah dari query builder; keduanya jadi ISO-8601. */
    private static function iso($value): ?string
    {
        if ($value === null || $value === '') {
            return null;
        }

        return $value instanceof \DateTimeInterface
            ? \Illuminate\Support\Carbon::instance($value)->toIso8601String()
            : \Illuminate\Support\Carbon::parse((string) $value)->toIso8601String();
    }

    private static function url(string $path): string
    {
        if (function_exists('getImagePath')) {
            return (string) getImagePath($path);
        }

        return str_starts_with($path, 'http') ? $path : asset('storage/' . ltrim($path, '/'));
    }

    /** Baris pemilik yang masih berlaku untuk sebuah ID (null kalau bebas). */
    public static function currentOwner(int $wareId): ?SpecialIdOwner
    {
        return SpecialIdOwner::query()
            ->where('ware_id', $wareId)
            ->where(fn ($q) => $q->whereNull('expires_at')->orWhere('expires_at', '>', Carbon::now()))
            ->orderByDesc('id')
            ->first();
    }

    /** Beri ID ke user (dari panel, hadiah, atau fitur lain). Belum dipakai: durasi mulai saat dipakai pertama kali. */
    public static function give(int $userId, int $wareId, ?int $days = null, string $source = 'admin', ?int $adminId = null): bool
    {
        $ware = SpecialIdWare::query()->find($wareId);
        if ($ware === null || $userId <= 0) {
            return false;
        }
        if (self::currentOwner($wareId) !== null) {
            return false;
        }

        // ID yang diberikan admin langsung dipakai penerima, jadi statusnya harus aktif
        // supaya app penerima mau menampilkannya (wornFor menolak ID nonaktif).
        if ((int) $ware->status !== 1) {
            $ware->status = 1;
            $ware->save();
        }

        $row = SpecialIdOwner::query()->create([
            'user_id' => $userId,
            'ware_id' => $wareId,
            'expires_at' => null,
            'first_worn_at' => null,
            'worn' => 0,
            'source' => $source,
            'gifted_by' => $adminId,
        ]);

        self::log($userId, $wareId, 'give', $adminId, $days === null ? null : $days . ' hari');

        // Yang baru dibeli atau diberikan langsung dipakai: ID asli terganti saat itu juga, tanpa harus menekan Pakai.
        // ID lain yang sedang dipakai ikut terlepas (wear() melepas semuanya dulu), dan durasi mulai dihitung di sini.
        if ($row->exists) {
            self::wear($userId, (int) $row->id);
        }

        return $row->exists;
    }

    /** Pakai ID. Durasi mulai berjalan di pemakaian pertama dan tidak berhenti saat dilepas. */
    public static function wear(int $userId, int $ownerId): array
    {
        $row = self::liveQuery($userId)->whereKey($ownerId)->first();
        if ($row === null) {
            return [false, 'ID tidak ditemukan'];
        }

        $ware = SpecialIdWare::query()->find($row->ware_id);
        if ($ware === null) {
            return [false, 'ID tidak ditemukan'];
        }

        if ($row->first_worn_at === null) {
            $row->first_worn_at = Carbon::now();
            $days = (int) $ware->days;
            if ($days > 0) {
                $row->expires_at = Carbon::now()->addDays($days);
            }
        }

        SpecialIdOwner::query()->where('user_id', $userId)->update(['worn' => 0]);
        $row->worn = 1;
        $row->save();

        self::log($userId, (int) $row->ware_id, 'wear');

        return [true, 'ID dipakai'];
    }

    public static function takeOff(int $userId): bool
    {
        $changed = SpecialIdOwner::query()->where('user_id', $userId)->update(['worn' => 0]);
        if ($changed > 0) {
            self::log($userId, 0, 'take_off');
        }

        return true;
    }

    /** Kirim ID yang belum pernah dipakai ke user lain. */
    public static function send(int $fromUserId, int $ownerId, int $toUserId): array
    {
        $row = self::liveQuery($fromUserId)->whereKey($ownerId)->first();
        if ($row === null) {
            return [false, 'ID tidak ditemukan'];
        }
        if ($row->first_worn_at !== null) {
            return [false, 'ID yang sudah pernah dipakai tidak bisa dikirim'];
        }
        if ($toUserId <= 0 || $toUserId === $fromUserId) {
            return [false, 'Penerima tidak valid'];
        }

        $row->user_id = $toUserId;
        $row->worn = 0;
        $row->source = 'gift';
        $row->gifted_by = $fromUserId;
        $row->save();

        self::log($fromUserId, (int) $row->ware_id, 'send', null, 'ke user ' . $toUserId);

        return [true, 'ID terkirim'];
    }

    /** @return array<int,array<string,mixed>> ID milik user, dipakai atau belum */
    public static function mine(int $userId): array
    {
        $rows = self::liveQuery($userId)->orderByDesc('id')->get();
        $out = [];
        foreach ($rows as $row) {
            $ware = SpecialIdWare::query()->find($row->ware_id);
            if ($ware === null) {
                continue;
            }
            $shape = self::shape($row, $ware);
            $shape['worn'] = (int) $row->worn === 1;
            $shape['can_send'] = $row->first_worn_at === null;
            $shape['first_worn_at'] = self::iso($row->first_worn_at);
            $out[] = $shape;
        }

        return $out;
    }

    private static function log(int $userId, int $wareId, string $action, ?int $adminId = null, ?string $note = null): void
    {
        SpecialIdLog::query()->create([
            'user_id' => $userId,
            'ware_id' => $wareId,
            'action' => $action,
            'admin_id' => $adminId,
            'note' => $note,
        ]);
    }
}
