<?php

namespace Modules\Mall\Tests\Feature\Store;

use App\Http\Middleware\CheckLatestToken;
use App\Http\Middleware\UpdateLastSeen;
use Illuminate\Support\Facades\DB;
use Laravel\Sanctum\Sanctum;
use Tests\Feature\Regression\RegressionTestCase;

/**
 * The store comes EMPTY, the admin adds the products from the panel; the feature arrives clean. Nothing the feature ships
 * (a seeder, a data file, a migration, a replay) writes a row of `wares`, and a store with no products answers the app with an empty list.
 */
class StoreShipsEmptyTest extends RegressionTestCase
{
    use \Modules\Mall\Tests\Support\OpensTheWallet;

    /** what writes a row of wares, in any of the shapes the code has used */
    private const WRITES_A_PRODUCT = [
        '/table\(\s*[\'"]wares[\'"]\s*\)\s*->\s*(insert|insertGetId|insertOrIgnore|updateOrInsert|upsert)\b/i',
        '/\bWare::\s*(create|insert|insertOrIgnore|firstOrCreate|updateOrCreate|upsert|forceCreate)\b/',
        '/INSERT\s+(IGNORE\s+)?INTO\s+[`"]?wares\b/i',
        '/REPLACE\s+INTO\s+[`"]?wares\b/i',
    ];

    /**
     * The one migration that adds a product: the couple-slots card (type 100) the couples feature sells.
     * SeatCardsTakeThePriceTheCallerPassesTest pins it
     * (adds the card once, never touches or duplicates an admin's own card). It is named here with its reason; any
     * other writer fails the scan.
     */
    private const THE_COUPLE_CARD_MIGRATION = '2026_11_16_120000_add_the_couple_slots_card_product_when_there_is_none.php';

    private function shipped(): array
    {
        $files = [];
        $root = module_path('Mall', 'Database');
        foreach (new \RecursiveIteratorIterator(new \RecursiveDirectoryIterator($root, \FilesystemIterator::SKIP_DOTS)) as $file) {
            $files[] = $file->getPathname();
        }

        return $files;
    }

    public function test_the_feature_ships_no_seeder_and_no_catalogue_data_file(): void
    {
        foreach ($this->shipped() as $path) {
            $this->assertStringNotContainsString('Seeders', str_replace('\\', '/', $path), 'a seeder ships with the store: ' . $path);
            $this->assertStringNotContainsString('store_wares', $path, 'a catalogue data file ships with the store: ' . $path);
        }
        $manifest = (string) file_get_contents(module_path('Mall', 'feature.json'));
        $this->assertStringNotContainsString('Seeder', $manifest, 'the manifest names a seeder');
        $this->assertStringNotContainsString('store_wares', (string) file_get_contents(module_path('Mall', 'legacy_names.php')));
    }

    public function test_no_migration_replay_or_seeder_of_the_feature_writes_a_product(): void
    {
        $this->assertNotEmpty($this->shipped(), 'the scan found nothing: it is blind');
        foreach ($this->shipped() as $path) {
            if (! str_ends_with($path, '.php')) {
                continue;
            }
            $code = (string) file_get_contents($path);
            if (basename($path) === self::THE_COUPLE_CARD_MIGRATION) {
                $this->assertStringContainsString("'type' => 100", $code, 'the allowed migration adds the type 100 card and nothing else');
                $this->assertSame(1, preg_match_all('/->insert\(/', $code), 'the allowed migration adds one row');
                continue;
            }
            foreach (self::WRITES_A_PRODUCT as $pattern) {
                $this->assertSame(0, preg_match($pattern, $code), basename($path) . ' writes a row of wares (' . $pattern . '): the store ships empty');
            }
        }
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:Wallet')]
    public function test_a_store_with_no_product_answers_an_empty_list_with_200(): void
    {
        $this->openTheWallet();
        $this->withoutMiddleware([CheckLatestToken::class, UpdateLastSeen::class]);
        DB::table('app_features')->updateOrInsert(['slug' => 'mall'], ['status' => 1]);
        \App\Support\FeatureSwitch::flush();
        DB::table('wares')->delete();   // inside the test's transaction
        Sanctum::actingAs($this->makeUser());

        foreach ([4, 5, 6, 7, 12, 28] as $type) {
            $this->getJson('/api/mall/wares?type=' . $type)->assertOk()->assertJsonPath('data', []);
        }
    }
}
