<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasTable('lucky_boxes')) {
            Schema::create('lucky_boxes', function (Blueprint $table): void {
                $table->id();
                $table->string('name', 100);
                $table->tinyInteger('type')->default(0)->comment('0 Normal, 1 Super');
                $table->bigInteger('coins')->default(0);
                $table->integer('users_num')->default(1);
                $table->string('image')->nullable();
                $table->integer('duration_hours')->default(24);
                $table->boolean('enabled')->default(true);
                $table->integer('sort')->default(0);
                $table->timestamps();
            });
        }

        if (! Schema::hasTable('box_uses')) {
            Schema::create('box_uses', function (Blueprint $table): void {
                $table->id();
                $table->unsignedBigInteger('box_id')->index();
                $table->unsignedBigInteger('user_id')->index();
                $table->unsignedBigInteger('venue_id')->nullable()->index();
                $table->tinyInteger('type')->default(0)->comment('0 Normal, 1 Super');
                $table->bigInteger('coins')->default(0);
                $table->integer('users_num')->default(1);
                $table->integer('used_num')->default(0);
                $table->integer('not_used_num')->default(1);
                $table->bigInteger('used_coins')->default(0);
                $table->bigInteger('unused_coins')->default(0);
                $table->boolean('is_closed')->default(false);
                $table->unsignedBigInteger('start_at')->default(0);
                $table->unsignedBigInteger('end_at')->default(0);
                $table->timestamps();

                $table->index(['venue_id', 'is_closed', 'end_at']);
                $table->index(['is_closed', 'end_at']);
            });
        }

        if (! Schema::hasTable('box_picks')) {
            Schema::create('box_picks', function (Blueprint $table): void {
                $table->id();
                $table->unsignedBigInteger('box_use_id');
                $table->unsignedBigInteger('user_id');
                $table->bigInteger('coins')->default(0);
                $table->boolean('is_winner')->default(false);
                $table->timestamps();

                $table->unique(['box_use_id', 'user_id']);
                $table->index('user_id');
            });
        }
    }

    public function down(): void
    {
        Schema::dropIfExists('box_picks');
        Schema::dropIfExists('box_uses');
        Schema::dropIfExists('lucky_boxes');
    }
};
