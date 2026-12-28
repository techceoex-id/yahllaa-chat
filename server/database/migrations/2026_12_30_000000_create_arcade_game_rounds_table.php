<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Ronde game wallet mandiri (Teen Patti & Food Wheel): hasil undian dan taruhan
 * disimpan di server supaya saldo wallet tidak bisa dimanipulasi dari halaman game.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('arcade_game_rounds', function (Blueprint $table) {
            $table->id();
            $table->unsignedBigInteger('user_id')->index();
            $table->string('game', 32);
            $table->string('round_key', 64);
            $table->json('bet_data')->nullable();
            $table->json('result_data')->nullable();
            $table->unsignedBigInteger('bet_amount')->default(0);
            $table->unsignedBigInteger('win_amount')->default(0);
            $table->unsignedBigInteger('ends_at_ms');
            $table->timestamp('settled_at')->nullable();
            $table->timestamps();

            $table->unique(['user_id', 'game', 'round_key']);
            $table->index(['user_id', 'game', 'created_at']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('arcade_game_rounds');
    }
};
