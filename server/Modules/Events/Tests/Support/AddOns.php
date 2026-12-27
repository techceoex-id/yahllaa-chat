<?php

namespace Modules\Events\Tests\Support;

use Nwidart\Modules\Facades\Module;

/** Is another feature installed and switched on? Module::isEnabled() throws when the module is not there at all. */
final class AddOns
{
    public static function on(string $module): bool
    {
        return Module::has($module) && Module::isEnabled($module);
    }
}
