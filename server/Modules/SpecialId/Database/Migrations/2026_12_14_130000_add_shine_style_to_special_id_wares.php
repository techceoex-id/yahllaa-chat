<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/** Gaya kilau: lewat (garis cahaya melintas) atau mengelilingi (cahaya berputar di tepi kapsul angka). */
return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasTable('special_id_wares')) {
            return;
        }

        Schema::table('special_id_wares', function (Blueprint $table): void {
            if (! Schema::hasColumn('special_id_wares', 'shine_style')) {
                $table->string('shine_style', 20)->default('sweep');
            }
        });
    }

    public function down(): void
    {
    }
};
