<?php

declare(strict_types=1);

namespace Modules\LuckyBox\Tests\Unit;

use Modules\LuckyBox\Services\LuckyBoxSettings;
use PHPUnit\Framework\TestCase;

class LuckyBoxSettingsTest extends TestCase
{
    public function test_default_duration_is_within_the_allowed_range(): void
    {
        $this->assertGreaterThanOrEqual(LuckyBoxSettings::NORMAL_DURATION_MIN, LuckyBoxSettings::NORMAL_DURATION_DEFAULT);
        $this->assertLessThanOrEqual(LuckyBoxSettings::NORMAL_DURATION_MAX, LuckyBoxSettings::NORMAL_DURATION_DEFAULT);
    }

    public function test_default_super_percent_is_within_the_allowed_range(): void
    {
        $this->assertGreaterThanOrEqual(LuckyBoxSettings::SUPER_PERCENT_MIN, LuckyBoxSettings::SUPER_PERCENT_DEFAULT);
        $this->assertLessThanOrEqual(LuckyBoxSettings::SUPER_PERCENT_MAX, LuckyBoxSettings::SUPER_PERCENT_DEFAULT);
    }

    public function test_default_icon_place_is_a_known_place(): void
    {
        $this->assertContains(LuckyBoxSettings::ICON_PLACE_DEFAULT, LuckyBoxSettings::ICON_PLACES);
    }
}
