<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (Schema::hasTable('lucky_boxes') && ! Schema::hasColumn('lucky_boxes', 'duration_minutes')) {
            Schema::table('lucky_boxes', function (Blueprint $table): void {
                $table->integer('duration_minutes')->nullable()->after('duration_hours');
            });
        }

        if (! Schema::hasTable('lucky_box_quantities')) {
            Schema::create('lucky_box_quantities', function (Blueprint $table): void {
                $table->id();
                $table->unsignedBigInteger('box_id')->index();
                $table->integer('users_num')->default(1);
                $table->timestamps();
            });
        }

        if (! Schema::hasTable('lucky_boxes')) {
            return;
        }

        // Isi durasi menit dari durasi jam yang sudah ada supaya kotak lama tetap berjalan.
        DB::table('lucky_boxes')->whereNull('duration_minutes')->update([
            'duration_minutes' => DB::raw('duration_hours * 60'),
        ]);

        // Kotak bawaan mendapat pilihan jumlah penangkap seperti di aplikasi (5/10/20 dan 10/50/100).
        foreach (DB::table('lucky_boxes')->orderBy('id')->get(['id', 'type']) as $box) {
            if (DB::table('lucky_box_quantities')->where('box_id', $box->id)->exists()) {
                continue;
            }
            $values = (int) $box->type === 1 ? [10, 50, 100] : [5, 10, 20];
            $now = now();
            foreach ($values as $value) {
                DB::table('lucky_box_quantities')->insert([
                    'box_id' => $box->id,
                    'users_num' => $value,
                    'created_at' => $now,
                    'updated_at' => $now,
                ]);
            }
        }
    }

    public function down(): void
    {
        Schema::dropIfExists('lucky_box_quantities');
        if (Schema::hasTable('lucky_boxes') && Schema::hasColumn('lucky_boxes', 'duration_minutes')) {
            Schema::table('lucky_boxes', function (Blueprint $table): void {
                $table->dropColumn('duration_minutes');
            });
        }
    }
};
