<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        foreach (['weekly_star_rank_prizes', 'weekly_star_target_prizes', 'weekly_star_awards'] as $tableName) {
            Schema::table($tableName, function (Blueprint $table) use ($tableName): void {
                if (! Schema::hasColumn($tableName, 'ware_id')) {
                    $table->unsignedBigInteger('ware_id')->nullable()->after('coins');
                }
                if (! Schema::hasColumn($tableName, 'ware_days')) {
                    $table->unsignedInteger('ware_days')->nullable()->after('ware_id');
                }
            });
        }
    }

    public function down(): void
    {
        foreach (['weekly_star_rank_prizes', 'weekly_star_target_prizes', 'weekly_star_awards'] as $tableName) {
            Schema::table($tableName, function (Blueprint $table) use ($tableName): void {
                if (Schema::hasColumn($tableName, 'ware_days')) {
                    $table->dropColumn('ware_days');
                }
                if (Schema::hasColumn($tableName, 'ware_id')) {
                    $table->dropColumn('ware_id');
                }
            });
        }
    }
};
