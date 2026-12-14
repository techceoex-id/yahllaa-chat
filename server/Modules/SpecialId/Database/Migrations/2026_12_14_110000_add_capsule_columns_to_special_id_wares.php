<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/** Kapsul di belakang angka ID: warna latar dan radius (kelengkungan), diatur per ID dari panel. */
return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasTable('special_id_wares')) {
            return;
        }

        Schema::table('special_id_wares', function (Blueprint $table): void {
            if (! Schema::hasColumn('special_id_wares', 'capsule_color')) {
                $table->string('capsule_color', 20)->nullable();
            }
            if (! Schema::hasColumn('special_id_wares', 'capsule_color2')) {
                $table->string('capsule_color2', 20)->nullable();
            }
            if (! Schema::hasColumn('special_id_wares', 'capsule_radius')) {
                $table->unsignedSmallInteger('capsule_radius')->default(20);
            }
        });
    }

    public function down(): void
    {
    }
};
