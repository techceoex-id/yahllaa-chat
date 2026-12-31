<?php

declare(strict_types=1);

namespace Modules\EventWeeklyStar\Providers;

use Illuminate\Foundation\Support\Providers\RouteServiceProvider as ServiceProvider;
use Illuminate\Support\Facades\Route;

class RouteServiceProvider extends ServiceProvider
{
    protected $moduleNamespace = 'Modules\EventWeeklyStar\Http\Controllers';

    public function map(): void
    {
        Route::middleware('web')
            ->namespace($this->moduleNamespace)
            ->group(module_path('EventWeeklyStar', '/Routes/web.php'));
    }
}
