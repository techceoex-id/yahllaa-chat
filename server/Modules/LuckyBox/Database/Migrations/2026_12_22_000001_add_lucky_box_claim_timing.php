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
        if (Schema::hasTable('box_uses')) {
            if (! Schema::hasColumn('box_uses', 'claim_at')) {
                Schema::table('box_uses', function (Blueprint $table): void {
                    $table->unsignedBigInteger('claim_at')->default(0)->after('end_at');
                });
            }
            if (! Schema::hasColumn('box_uses', 'shares')) {
                Schema::table('box_uses', function (Blueprint $table): void {
                    $table->longText('shares')->nullable()->after('unused_coins');
                });
            }
            // Kotak lama tetap bisa diklaim seperti sebelumnya; kotak baru memakai hitung mundur dari panel.
            DB::table('box_uses')->where('claim_at', 0)->update([
                'claim_at' => DB::raw('start_at'),
            ]);
        }

        if (Schema::hasTable('box_picks') && ! Schema::hasColumn('box_picks', 'is_biggest')) {
            Schema::table('box_picks', function (Blueprint $table): void {
                $table->boolean('is_biggest')->default(false)->after('is_winner');
            });
        }
    }

    public function down(): void
    {
        if (Schema::hasTable('box_picks') && Schema::hasColumn('box_picks', 'is_biggest')) {
            Schema::table('box_picks', function (Blueprint $table): void {
                $table->dropColumn('is_biggest');
            });
        }
        if (Schema::hasTable('box_uses')) {
            if (Schema::hasColumn('box_uses', 'shares')) {
                Schema::table('box_uses', function (Blueprint $table): void {
                    $table->dropColumn('shares');
                });
            }
            if (Schema::hasColumn('box_uses', 'claim_at')) {
                Schema::table('box_uses', function (Blueprint $table): void {
                    $table->dropColumn('claim_at');
                });
            }
        }
    }
};
