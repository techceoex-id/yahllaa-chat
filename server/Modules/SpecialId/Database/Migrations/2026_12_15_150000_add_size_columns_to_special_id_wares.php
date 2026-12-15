<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/** Ukuran tampilan angka ID diatur dari panel: tinggi kapsul dan besar angka, per ID. */
return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasTable('special_id_wares')) {
            return;
        }

        Schema::table('special_id_wares', function (Blueprint $table): void {
            if (! Schema::hasColumn('special_id_wares', 'capsule_height')) {
                $table->unsignedSmallInteger('capsule_height')->default(22);
            }
            if (! Schema::hasColumn('special_id_wares', 'number_size')) {
                $table->unsignedSmallInteger('number_size')->default(15);
            }
        });
    }

    public function down(): void
    {
    }
};
