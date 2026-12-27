<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasTable('lucky_boxes') || ! Schema::hasTable('lucky_box_quantities')) {
            return;
        }

        $existingCoins = DB::table('lucky_boxes')->pluck('coins')->map(fn ($v): int => (int) $v)->all();
        $now = now();

        foreach ([1000, 5000] as $coins) {
            if (in_array($coins, $existingCoins, true)) {
                continue;
            }

            $boxId = DB::table('lucky_boxes')->insertGetId([
                'name' => 'Normal Box ' . number_format($coins),
                'type' => 0,
                'coins' => $coins,
                'users_num' => 10,
                'image' => null,
                'duration_hours' => 24,
                'duration_minutes' => 1440,
                'enabled' => 1,
                'sort' => 0,
                'created_at' => $now,
                'updated_at' => $now,
            ]);

            foreach ([5, 10, 20] as $value) {
                DB::table('lucky_box_quantities')->insert([
                    'box_id' => $boxId,
                    'users_num' => $value,
                    'created_at' => $now,
                    'updated_at' => $now,
                ]);
            }
        }
    }

    public function down(): void
    {
        // data bawaan tidak dihapus saat rollback
    }
};
