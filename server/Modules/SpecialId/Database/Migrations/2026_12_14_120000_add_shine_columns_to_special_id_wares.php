<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/** Kilau di angka ID: warna garis cahaya yang lewat dan kecepatannya, diatur per ID dari panel. */
return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasTable('special_id_wares')) {
            return;
        }

        Schema::table('special_id_wares', function (Blueprint $table): void {
            if (! Schema::hasColumn('special_id_wares', 'shine_color')) {
                $table->string('shine_color', 20)->nullable();
            }
            if (! Schema::hasColumn('special_id_wares', 'shine_speed')) {
                $table->unsignedSmallInteger('shine_speed')->default(3);
            }
        });
    }

    public function down(): void
    {
    }
};
