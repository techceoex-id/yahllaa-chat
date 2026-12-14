<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * Mode 4 (Game) is gone from the room-mode catalogue (owner, 2026-09-16: "we
 * meant to build it and never did - remove it completely"). Its switch, name
 * and image rows now belong to no mode, so they are deleted by exact key.
 *
 * Measured read-only before writing this: demo carried room_mode_4=1 (its
 * room_mode_name_4=game was already deleted by
 * 2026_09_16_200000_drop_room_mode_names_written_by_the_panel_bug), the clients
 * carried none, and no room on any of the five is stored
 * in mode 4 - so no room has to be moved out of it.
 */
return new class extends Migration
{
    private const KEYS = ['room_mode_4', 'room_mode_name_4', 'room_mode_image_4'];

    public function up(): void
    {
        if (!Schema::hasTable('settings')) {
            return;
        }

        DB::table('settings')->whereIn('key', self::KEYS)->delete();

        // Every reader memoizes forever: each key under its bare name
        // (getSettingCash), the whole table (all_settings) and the mode
        // name/image rows as one entry (meta()).
        foreach (self::KEYS as $key) {
            Cache::forget($key);
        }
        Cache::forget('all_settings');
        Cache::forget('room_modes_meta'); // RoomModeService::meta(), frozen here
    }

    /** Not reversible: there is no mode 4 left for these rows to configure. */
    public function down(): void
    {
    }
};
