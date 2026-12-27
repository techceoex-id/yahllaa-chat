<?php

namespace Modules\Events\Tests\Feature;

use PHPUnit\Framework\Attributes\Group;
use Tests\TestCase;

/**
 * The panel calls the events by the name of the app and the market wherever it shows it: the menu section, the reports page and the rules page.
 * No text of theirs spells the older word without its hamza. Read from the lang files of the open event features.
 */
class EventsArabicNameHasTheHamzaTest extends TestCase
{
    private const FILES = [
        'Modules/Events/Resources/lang/ar.json',
        'Modules/EventChargeKing/Resources/lang/ar.json',
        'Modules/EventWeeklyStar/Resources/lang/ar.json',
        'Modules/EventWeeklyStar/Resources/lang/ar/admin.php',
        'Modules/EventWeeklyCp/Resources/lang/ar.json',
        'Modules/EventWeeklyCp/Resources/lang/ar/admin.php',
    ];

    #[Group('needs:EventChargeKing')]
    #[Group('needs:EventWeeklyCp')]
    #[Group('needs:EventWeeklyStar')]
    public function test_no_arabic_text_of_the_open_event_features_spells_events_without_the_hamza(): void
    {
        foreach (self::FILES as $file) {
            $this->assertStringNotContainsString('الاحداث', (string) file_get_contents(base_path($file)), $file);
        }
    }

    public function test_the_menu_section_and_the_reports_page_read_with_the_hamza(): void
    {
        $ar = json_decode((string) file_get_contents(base_path('Modules/Events/Resources/lang/ar.json')), true);

        $this->assertSame('الفعاليات', $ar['events']);
        $this->assertSame('تقارير الفعاليات', $ar['event-reports']);
        $this->assertSame('تقارير الفعاليات', $ar['Event Report']);
        $this->assertSame('قواعد الفعاليات', $ar['Event Rules']);
    }
}
