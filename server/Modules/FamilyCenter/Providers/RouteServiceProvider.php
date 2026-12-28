<?php

declare(strict_types=1);

namespace Modules\FamilyCenter\Providers;

use Illuminate\Foundation\Support\Providers\RouteServiceProvider as ServiceProvider;
use Illuminate\Support\Facades\Route;

class RouteServiceProvider extends ServiceProvider
{
    protected $moduleNamespace = 'Modules\FamilyCenter\Http\Controllers';

    public function map(): void
    {
        Route::prefix('api')
            ->middleware('api')
            ->namespace($this->moduleNamespace)
            ->group(module_path('FamilyCenter', '/Routes/api.php'));

        Route::middleware('web')
            ->namespace($this->moduleNamespace)
            ->group(module_path('FamilyCenter', '/Routes/web.php'));
    }
}
