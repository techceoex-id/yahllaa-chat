<?php

namespace Modules\Mall\Tests\Feature\Admin;

use Modules\Mall\Admin\Controllers\WareController;
use App\Models\Admin;
use Modules\Mall\Services\Wear\WearService;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Support\Facades\DB;
use Tests\Concerns\ProvisionsAdminRbac;
use Tests\TestCase;

/** Every type a user can wear has a name in the Type column of the wares screen. */
class WareTypeColumnNamesEveryWearableTypeTest extends TestCase
{
    use DatabaseTransactions;
    use ProvisionsAdminRbac;

    public function test_every_type_a_user_can_wear_has_a_name_in_the_type_column(): void
    {
        $names = WareController::typeNames();

        foreach (WearService::SLOT_TO_TYPE as $slot => $type) {
            $this->assertArrayHasKey($type, $names, "slot {$slot} wears type {$type}: the Type column has no name for it");
            $this->assertNotSame('', trim((string) $names[$type]));
        }
        foreach (WearService::WEARABLE as $type) {
            if ($type === 25) {
                continue; // the special id: its own screen, not a ware type of this one
            }
            $this->assertArrayHasKey($type, $names, "type {$type} is wearable but has no name in the Type column");
        }
    }
    /** type 12 is the wabble everywhere: no Arabic text of the panel or the app may call it an entrance effect */
    public function test_no_arabic_text_calls_the_wabble_the_entry_effect(): void
    {
        $ar = json_decode(file_get_contents(module_path('Mall', 'Resources/lang/ar.json')), true);
        $api = require resource_path('lang/ar/api.php');

        foreach (['wapel', 'mall_ware_wabble', 'mall_ware_any'] as $key) {
            $this->assertStringContainsString('الوابل', $ar[$key], $key);
        }
        if (isset($api['expired_aristocracy'])) {
            $this->assertStringContainsString('الوابل', $api['expired_aristocracy']);
        }

        $files = array_merge([module_path('Mall', 'Resources/lang/ar.json')], glob(resource_path('lang/ar/*.php')) ?: [], glob(base_path('Modules/*/Resources/lang/ar{.json,/*.php}'), GLOB_BRACE) ?: []);
        foreach ($files as $file) {
            $this->assertStringNotContainsString('تأثير الدخول', (string) file_get_contents($file), basename($file) . ' still says «تأثير الدخول»');
        }
    }

}
