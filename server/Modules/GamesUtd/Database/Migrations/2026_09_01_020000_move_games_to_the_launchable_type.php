<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Schema;

/**
 * Games stored as type 4 cannot be opened.
 *
 * GamesView.openGame() in the app launches a game only when its type is 3;
 * anything else renders `const SizedBox()` inside a transparent modal sheet,
 * so tapping a game appears to open something and then shows nothing at all.
 * Every field in the panel — grid, form, and the JSON import modal — offered
 * exactly one type, 4, which is the value that cannot be launched. Reported
 * from a live client after the games list itself was already working.
 *
 * The out-of-room launcher has no type check, which is why the same games
 * opened fine from the home screen and only failed inside a room.
 */
return new class extends Migration
{
    public function up(): void
    {
        if (!Schema::hasTable('all_games')) {
            return;
        }

        // The values are written out, not read from AllGame::TYPE_*.
        //
        // A migration is a record of what the database did on a date; the model
        // is code that keeps changing. Tying one to the other breaks the moment
        // they travel apart - and they do: deploy-client.sh ships migrations on
        // their own first (--migrate-first), precisely so the schema is ready
        // before the code that needs it arrives. This migration then ran with
        // the OLD model in the container and died on
        // "Undefined constant AllGame::TYPE_UTD_GAMES_LEGACY", stopping a
        // client release. Measured on a client, 2026-09-07.
        //
        // 4 = the legacy type, 3 = the type the app can actually open.
        $moved = DB::table('all_games')
            ->where('type', 4)
            ->update(['type' => 3, 'updated_at' => now()]);

        if ($moved > 0) {
            Log::info('move_games_to_the_launchable_type: games moved to the type the app opens', [
                'rows' => $moved,
                'from' => 4,
                'to'   => 3,
            ]);
        }
    }

    /**
     * Deliberately not reversed: putting these rows back on type 4 would restore
     * games that open to a blank screen. Nothing reads the old value.
     */
    public function down(): void
    {
    }
};
