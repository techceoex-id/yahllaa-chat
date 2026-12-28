<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    private const GAMES = [
        ['custom_id' => 'teenpatti', 'slug' => 'teenpatti', 'name' => 'Teen Patti'],
        ['custom_id' => 'food-wheel', 'slug' => 'food-wheel', 'name' => 'Food Wheel'],
    ];

    public function up(): void
    {
        if (! Schema::hasTable('all_games')) {
            return;
        }

        $base = rtrim((string) config('app.url'), '/');
        if ($base === '') {
            $base = rtrim(url('/'), '/');
        }

        foreach (self::GAMES as $game) {
            $url = $base . '/mini-game/' . $game['slug'] . '/index.html';
            $icon = $base . '/mini-game/' . $game['slug'] . '/icon.png';
            $now = now();

            $data = [
                'custom_id' => $game['custom_id'],
                'name' => $game['name'],
                'name_en' => $game['name'],
                'type' => 0,
                'is_enable' => 1,
                'screen_mode' => 1,
                'url' => $url,
                'mini_url' => $url,
                'hd_url' => $url,
                'image' => $icon,
                'provider_code' => 'utd',
                'updated_at' => $now,
            ];

            $existing = DB::table('all_games')->where('custom_id', $game['custom_id'])->first();
            if ($existing) {
                DB::table('all_games')->where('id', $existing->id)->update($data);
            } else {
                $data['created_at'] = $now;
                DB::table('all_games')->insert($data);
            }
        }
    }

    public function down(): void
    {
        if (! Schema::hasTable('all_games')) {
            return;
        }

        DB::table('all_games')->whereIn('custom_id', ['teenpatti', 'food-wheel'])->delete();
    }
};
