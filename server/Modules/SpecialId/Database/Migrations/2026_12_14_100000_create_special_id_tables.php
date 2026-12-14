<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasTable('special_id_categories')) {
            Schema::create('special_id_categories', function (Blueprint $table): void {
                $table->id();
                $table->string('name', 100);
                $table->tinyInteger('status')->default(1);
                $table->integer('sort')->default(0);
                $table->timestamps();
            });
        }

        if (! Schema::hasTable('special_id_wares')) {
            Schema::create('special_id_wares', function (Blueprint $table): void {
                $table->id();
                $table->string('value', 10)->unique();
                $table->unsignedBigInteger('category_id')->nullable()->index();
                $table->unsignedBigInteger('price')->default(0);
                $table->integer('days')->default(30);
                $table->tinyInteger('vip_level')->default(0);
                $table->string('color', 20)->nullable();
                $table->string('color2', 20)->nullable();
                $table->string('color3', 20)->nullable();
                $table->string('color4', 20)->nullable();
                $table->string('effect', 20)->default('static');
                $table->integer('plate_level')->default(0);
                $table->tinyInteger('status')->default(1);
                $table->tinyInteger('for_sale')->default(1);
                $table->timestamps();
            });
        }

        if (! Schema::hasTable('special_id_plates')) {
            Schema::create('special_id_plates', function (Blueprint $table): void {
                $table->id();
                $table->integer('level')->unique();
                $table->string('image', 255)->nullable();
                $table->string('image_type', 20)->default('svga');
                $table->timestamps();
            });
        }

        if (! Schema::hasTable('special_id_owners')) {
            Schema::create('special_id_owners', function (Blueprint $table): void {
                $table->id();
                $table->unsignedBigInteger('user_id')->index();
                $table->unsignedBigInteger('ware_id')->index();
                $table->timestamp('expires_at')->nullable();
                $table->timestamp('first_worn_at')->nullable();
                $table->tinyInteger('worn')->default(0);
                $table->string('source', 40)->default('admin');
                $table->unsignedBigInteger('gifted_by')->nullable();
                $table->timestamps();
            });
        }

        if (! Schema::hasTable('special_id_logs')) {
            Schema::create('special_id_logs', function (Blueprint $table): void {
                $table->id();
                $table->unsignedBigInteger('user_id')->index();
                $table->unsignedBigInteger('ware_id')->index();
                $table->string('action', 30);
                $table->unsignedBigInteger('admin_id')->nullable();
                $table->string('note', 255)->nullable();
                $table->timestamps();
            });
        }
    }

    public function down(): void
    {
        // data tetap disimpan; modul dilepas tanpa menghapus isinya
    }
};
