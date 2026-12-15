<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * Special ID yang sudah dibeli atau diberikan sebelum "langsung dipakai" ada belum terpasang (worn = 0), jadi UID asli masih tampil.
 * Pasang yang terbaru milik tiap user yang belum memakai ID mana pun, dan mulai hitung durasinya.
 */
return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasTable('special_id_owners') || ! Schema::hasTable('special_id_wares')) {
            return;
        }

        $users = DB::table('special_id_owners')->select('user_id')->distinct()->pluck('user_id');
        foreach ($users as $userId) {
            $hasWorn = DB::table('special_id_owners')->where('user_id', $userId)->where('worn', 1)->exists();
            if ($hasWorn) {
                continue;
            }
            $row = DB::table('special_id_owners')
                ->where('user_id', $userId)
                ->where(fn ($q) => $q->whereNull('expires_at')->orWhere('expires_at', '>', now()))
                ->orderByDesc('id')
                ->first();
            if ($row === null) {
                continue;
            }
            $update = ['worn' => 1, 'updated_at' => now()];
            if ($row->first_worn_at === null) {
                $days = (int) (DB::table('special_id_wares')->where('id', $row->ware_id)->value('days') ?? 0);
                $update['first_worn_at'] = now();
                if ($days > 0) {
                    $update['expires_at'] = now()->addDays($days);
                }
            }
            DB::table('special_id_owners')->where('id', $row->id)->update($update);
        }
    }

    public function down(): void
    {
    }
};
