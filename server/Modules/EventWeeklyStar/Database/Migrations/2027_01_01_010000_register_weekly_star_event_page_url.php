<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasTable('general_roles')) {
            return;
        }

        $exists = DB::table('general_roles')->where('type', 'weekly_star')->exists();
        if ($exists) {
            DB::table('general_roles')
                ->where('type', 'weekly_star')
                ->where(function ($query): void {
                    $query->whereNull('url')->orWhere('url', '');
                })
                ->update(['url' => '/events/weekly-star', 'updated_at' => now()]);

            return;
        }

        DB::table('general_roles')->insert([
            'type' => 'weekly_star',
            'url' => '/events/weekly-star',
            'created_at' => now(),
            'updated_at' => now(),
        ]);
    }

    public function down(): void
    {
        if (Schema::hasTable('general_roles')) {
            DB::table('general_roles')
                ->where('type', 'weekly_star')
                ->where('url', '/events/weekly-star')
                ->delete();
        }
    }
};
