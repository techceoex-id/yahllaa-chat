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
        if (Schema::hasTable('users') && ! Schema::hasColumn('users', 'family_id')) {
            Schema::table('users', function (Blueprint $table): void {
                $table->unsignedBigInteger('family_id')->nullable()->after('id')->index();
            });
        }

        if (! Schema::hasTable('family_levels')) {
            Schema::create('family_levels', function (Blueprint $table): void {
                $table->id();
                $table->string('name', 100);
                $table->string('icon')->nullable();
                $table->string('background')->nullable();
                $table->unsignedBigInteger('experience_required')->default(0);
                $table->integer('max_members')->default(20);
                $table->integer('max_admins')->default(2);
                $table->integer('sort')->default(0);
                $table->timestamps();
                $table->index(['experience_required', 'sort']);
            });
        }

        if (! Schema::hasTable('families')) {
            Schema::create('families', function (Blueprint $table): void {
                $table->id();
                $table->unsignedBigInteger('owner_id')->index();
                $table->string('name', 100);
                $table->string('intro', 500)->default('');
                $table->string('notice', 500)->default('');
                $table->string('image')->nullable();
                $table->unsignedBigInteger('experience')->default(0);
                $table->unsignedBigInteger('level_id')->nullable()->index();
                $table->timestamps();
                $table->index(['experience', 'id']);
            });
        }

        if (! Schema::hasTable('family_members')) {
            Schema::create('family_members', function (Blueprint $table): void {
                $table->id();
                $table->unsignedBigInteger('family_id')->index();
                $table->unsignedBigInteger('user_id')->unique();
                $table->tinyInteger('role')->default(3)->comment('1 owner, 2 admin, 3 member');
                $table->timestamp('joined_at')->nullable();
                $table->timestamps();
                $table->index(['family_id', 'role']);
            });
        }

        if (! Schema::hasTable('family_join_requests')) {
            Schema::create('family_join_requests', function (Blueprint $table): void {
                $table->id();
                $table->unsignedBigInteger('family_id')->index();
                $table->unsignedBigInteger('user_id')->index();
                $table->tinyInteger('status')->default(0)->comment('0 pending, 1 accepted, 2 rejected');
                $table->unsignedBigInteger('handled_by')->nullable();
                $table->timestamp('handled_at')->nullable();
                $table->timestamps();
                $table->index(['family_id', 'status']);
                $table->index(['user_id', 'status']);
            });
        }

        if (! Schema::hasTable('family_reports')) {
            Schema::create('family_reports', function (Blueprint $table): void {
                $table->id();
                $table->unsignedBigInteger('family_id')->index();
                $table->unsignedBigInteger('user_id')->index();
                $table->string('reason', 40);
                $table->text('details')->nullable();
                $table->timestamps();
                $table->unique(['family_id', 'user_id']);
            });
        }
    }

    public function down(): void
    {
        Schema::dropIfExists('family_reports');
        Schema::dropIfExists('family_join_requests');
        Schema::dropIfExists('family_members');
        Schema::dropIfExists('families');
        Schema::dropIfExists('family_levels');
        if (Schema::hasTable('users') && Schema::hasColumn('users', 'family_id')) {
            Schema::table('users', function (Blueprint $table): void {
                $table->dropColumn('family_id');
            });
        }
    }
};
