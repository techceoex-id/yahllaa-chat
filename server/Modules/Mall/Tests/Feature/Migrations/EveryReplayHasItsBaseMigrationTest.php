<?php

namespace Modules\Mall\Tests\Feature\Migrations;

use Illuminate\Database\Migrations\Migration;
use Tests\TestCase;

/**
 * feature:install mall on today's base: every wrapper of this module replays a base migration the schema baseline replaced, so the base
 * has no file of that name; the module carries the copy in Database/Replays. 2026_10_09_110100 was missing there: the install died with
 * "Failed opening required .../2026_10_09_110100_add_special_id_style_columns_to_wares.php" (the app on App Go Dev).
 */
class EveryReplayHasItsBaseMigrationTest extends TestCase
{
    public function test_every_replayed_base_migration_is_carried_in_replays(): void
    {
        $wrappers = glob(base_path('Modules/Mall/Database/Migrations/*.php')) ?: [];
        $named = 0;
        foreach ($wrappers as $wrapper) {
            if (preg_match("/BaseMigrationReplay::replay\(\s*'(\d{4}_\d{2}_\d{2}_\d{6}_\w+)'/", (string) file_get_contents($wrapper), $m) !== 1) {
                continue;
            }
            $named++;
            $this->assertFileExists(
                base_path('Modules/Mall/Database/Replays/' . $m[1] . '.php'),
                basename($wrapper) . ' replays ' . $m[1] . ', which the module does not carry in Database/Replays: feature:install mall fails on a base without that file'
            );
        }
        $this->assertGreaterThanOrEqual(7, $named);
    }

    public function test_the_special_id_style_replay_is_a_loadable_migration(): void
    {
        $path = base_path('Modules/Mall/Database/Replays/2026_10_09_110100_add_special_id_style_columns_to_wares.php');
        $this->assertFileExists($path);
        $this->assertInstanceOf(Migration::class, require $path);
    }
}
