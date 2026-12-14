<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * all_games is the catalog the app's launcher reads, and it carried no record
 * of WHO serves each game. The provider lived only in game_provider_settings,
 * unreferenced, so the two could not be reconciled: on 2026-09-14 the single
 * provider row was deleted straight out of a live database and the catalog kept
 * looking perfectly healthy — ten enabled games pointing at nobody, still
 * launching from a Redis entry that Common::getByCode caches forever.
 *
 * The column makes that link explicit and checkable.
 *
 * Backfill is 'utd' for every existing row, which is not a guess: UTD Games is
 * the only provider the individual-game path has ever had (the loop in
 * VerifyLeaderCCMiddleWare iterates a hardcoded ['utd'], and every catalog row
 * measured across all five clients is a UTD title). Reading the column today
 * therefore returns exactly what the code already assumes, so nothing changes
 * behaviour — the value only starts to matter when a second provider is added.
 *
 * Deliberately NOT a foreign key to game_provider_settings.provider_code, and
 * not because it would fail: it would apply cleanly on all five clients today
 * (three clients each hold a provider_code='utd' row, and one client and the demo
 * hold no catalog rows at all, so there is nothing to satisfy). An FK would in
 * fact have refused the delete that caused the incident. It is left out because
 * it changes what the admin panel is allowed to delete, and that is a decision
 * about how the panel behaves rather than one a schema patch makes on its own.
 */
return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasTable('all_games') || Schema::hasColumn('all_games', 'provider_code')) {
            return;
        }

        Schema::table('all_games', function (Blueprint $table) {
            $table->string('provider_code')->default('utd')->after('id')->index();
        });

        // Existing rows already took the column default, but say it explicitly:
        // the default protects new rows, this protects rows written by a client
        // that ran an older schema.
        DB::table('all_games')->whereNull('provider_code')->update(['provider_code' => 'utd']);
    }

    public function down(): void
    {
        if (! Schema::hasTable('all_games') || ! Schema::hasColumn('all_games', 'provider_code')) {
            return;
        }

        Schema::table('all_games', function (Blueprint $table) {
            $table->dropIndex(['provider_code']);
            $table->dropColumn('provider_code');
        });
    }
};
