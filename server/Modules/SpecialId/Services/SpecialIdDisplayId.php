<?php

declare(strict_types=1);

namespace Modules\SpecialId\Services;

use App\Contracts\DisplayId;
use App\Models\User;
use Illuminate\Support\Facades\DB;

/**
 * Nomor yang dipakai seseorang: ID khusus yang sedang dipakai (kalau ada), kalau tidak uid-nya.
 * Modul ini yang tahu ID khusus, jadi dialah yang mengisi port DisplayId milik base supaya kotak
 * pencarian menemukan orang lewat nomor ID khususnya, bukan cuma lewat uid.
 */
class SpecialIdDisplayId implements DisplayId
{
    public function displayFor(User $user): string
    {
        $worn = SpecialIds::wornFor((int) $user->id);
        $value = is_array($worn) ? trim((string) ($worn['value'] ?? '')) : '';

        return $value !== '' ? $value : (string) ($user->uid ?? $user->id);
    }

    public function resolveSearch(string $query): ?int
    {
        $ids = $this->userIdsMatching($query, 'exact');

        return $ids === [] ? null : (int) $ids[0];
    }

    public function userIdsMatching(string $query, string $mode = 'contains'): array
    {
        $value = trim($query);
        if ($value === '') {
            return [];
        }

        $q = DB::table('special_id_owners as o')
            ->join('special_id_wares as w', 'w.id', '=', 'o.ware_id')
            ->where('w.status', 1)
            ->where('o.worn', 1)
            ->where(fn ($x) => $x->whereNull('o.expires_at')->orWhere('o.expires_at', '>', now()));

        if ($mode === 'exact') {
            $q->where('w.value', $value);
        } elseif ($mode === 'starts') {
            $q->where('w.value', 'like', $value . '%');
        } else {
            $q->where('w.value', 'like', '%' . $value . '%');
        }

        // satu orang bisa punya beberapa baris; ambil yang terbaru dulu, tanpa DISTINCT (MySQL menolak ORDER BY di luar SELECT)
        return array_values(array_unique($q->orderByDesc('o.id')->pluck('o.user_id')->map(fn ($i) => (int) $i)->all()));
    }

    public function isSoldNumber(string $value): bool
    {
        $value = trim($value);

        return $value !== '' && DB::table('special_id_wares')->where('value', $value)->exists();
    }
}
