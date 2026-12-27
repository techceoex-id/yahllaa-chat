<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasTable('lucky_boxes')) {
            return;
        }

        if (DB::table('lucky_boxes')->count() > 0) {
            return;
        }

        $now = now();
        DB::table('lucky_boxes')->insert([
            [
                'name' => 'Normal Box',
                'type' => 0,
                'coins' => 10000,
                'users_num' => 10,
                'image' => null,
                'duration_hours' => 24,
                'enabled' => 1,
                'sort' => 1,
                'created_at' => $now,
                'updated_at' => $now,
            ],
            [
                'name' => 'Super Box',
                'type' => 1,
                'coins' => 100000,
                'users_num' => 100,
                'image' => null,
                'duration_hours' => 24,
                'enabled' => 1,
                'sort' => 2,
                'created_at' => $now,
                'updated_at' => $now,
            ],
        ]);
    }

    public function down(): void
    {
        // data bawaan tidak dihapus saat rollback
    }
};
