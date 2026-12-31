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
        Schema::create('weekly_star_editions', function (Blueprint $table): void {
            $table->id();
            $table->string('title', 150);
            $table->string('subtitle', 255)->nullable();
            $table->string('banner_url', 500)->nullable();
            $table->text('rules_id')->nullable();
            $table->text('rules_en')->nullable();
            $table->text('rules_ar')->nullable();
            $table->timestamp('start_at')->nullable();
            $table->timestamp('end_at')->nullable();
            $table->string('status', 20)->default('active');
            $table->json('gift_ids')->nullable();
            $table->timestamp('settled_at')->nullable();
            $table->timestamps();
            $table->index(['status', 'start_at', 'end_at']);
        });

        Schema::create('weekly_star_rank_prizes', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('edition_id')->constrained('weekly_star_editions')->cascadeOnDelete();
            $table->string('board', 20)->default('sender');
            $table->unsignedInteger('rank_from')->default(1);
            $table->unsignedInteger('rank_to')->default(1);
            $table->string('prize_name', 150);
            $table->unsignedBigInteger('coins')->default(0);
            $table->text('description')->nullable();
            $table->timestamps();
        });

        Schema::create('weekly_star_target_prizes', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('edition_id')->constrained('weekly_star_editions')->cascadeOnDelete();
            $table->string('board', 20)->default('sender');
            $table->unsignedBigInteger('target_value')->default(0);
            $table->string('prize_name', 150);
            $table->unsignedBigInteger('coins')->default(0);
            $table->text('description')->nullable();
            $table->timestamps();
        });

        Schema::create('weekly_star_awards', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('edition_id')->constrained('weekly_star_editions')->cascadeOnDelete();
            $table->unsignedBigInteger('user_id');
            $table->string('kind', 20)->default('rank');
            $table->string('board', 20)->default('sender');
            $table->unsignedInteger('rank_no')->nullable();
            $table->unsignedBigInteger('target_value')->nullable();
            $table->string('prize_name', 150);
            $table->unsignedBigInteger('coins')->default(0);
            $table->string('status', 20)->default('pending');
            $table->string('award_key', 255)->unique();
            $table->timestamp('paid_at')->nullable();
            $table->timestamps();
            $table->index(['edition_id', 'user_id']);
        });

        if (Schema::hasTable('admin_menu')) {
            $parent = DB::table('admin_menu')->where('title', 'Events')->where('parent_id', 0)->first();
            if ($parent && ! DB::table('admin_menu')->where('uri', 'events/weekly-star')->exists()) {
                DB::table('admin_menu')->insert([
                    'parent_id' => (int) $parent->id,
                    'order' => ((int) DB::table('admin_menu')->where('parent_id', (int) $parent->id)->max('order')) + 1,
                    'title' => 'Weekly Star',
                    'icon' => 'fa-star',
                    'uri' => 'events/weekly-star',
                    'permission' => 'browse-event_report',
                    'created_at' => now(),
                    'updated_at' => now(),
                    'arranged' => 0,
                    'hidden' => 0,
                ]);
            }
        }

        if (Schema::hasTable('general_roles') && ! DB::table('general_roles')->where('type', 'weekly_star')->exists()) {
            DB::table('general_roles')->insert([
                'type' => 'weekly_star',
                'url' => '/events/weekly-star',
                'desc_en' => "Weekly Star is a weekly gift competition. Send or receive the selected gifts to collect points and climb the leaderboard. Top ranks and achievement targets win prizes.\n\nThe event runs automatically every week, and special editions can be set from the panel.",
                'desc_id' => "Weekly Star adalah kompetisi gift mingguan. Kirim atau terima gift pilihan untuk mengumpulkan poin dan naik di peringkat. Peringkat teratas dan target pencapaian mendapatkan hadiah.\n\nEvent berjalan otomatis setiap minggu, dan edisi spesial bisa diatur dari panel.",
                'created_at' => now(),
                'updated_at' => now(),
            ]);
        }
    }

    public function down(): void
    {
        Schema::dropIfExists('weekly_star_awards');
        Schema::dropIfExists('weekly_star_target_prizes');
        Schema::dropIfExists('weekly_star_rank_prizes');
        Schema::dropIfExists('weekly_star_editions');

        if (Schema::hasTable('admin_menu')) {
            DB::table('admin_menu')->where('uri', 'events/weekly-star')->delete();
        }
    }
};
