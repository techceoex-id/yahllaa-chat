<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (Schema::hasTable('box_uses') && ! Schema::hasColumn('box_uses', 'from_venue_id')) {
            Schema::table('box_uses', function (Blueprint $table): void {
                $table->unsignedBigInteger('from_venue_id')->nullable()->after('venue_id');
            });
        }
    }

    public function down(): void
    {
        if (Schema::hasTable('box_uses') && Schema::hasColumn('box_uses', 'from_venue_id')) {
            Schema::table('box_uses', function (Blueprint $table): void {
                $table->dropColumn('from_venue_id');
            });
        }
    }
};
