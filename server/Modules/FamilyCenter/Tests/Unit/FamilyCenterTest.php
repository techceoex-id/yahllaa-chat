<?php

declare(strict_types=1);

namespace Modules\FamilyCenter\Tests\Unit;

use Modules\FamilyCenter\Services\FamilyCenterSettings;
use Tests\TestCase;

class FamilyCenterTest extends TestCase
{
    public function test_family_settings_defaults_are_valid(): void
    {
        $this->assertGreaterThanOrEqual(0, FamilyCenterSettings::creationPrice());
    }
}
