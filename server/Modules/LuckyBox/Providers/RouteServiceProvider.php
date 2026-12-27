<?php

declare(strict_types=1);

namespace Modules\LuckyBox\Providers;

use Illuminate\Foundation\Support\Providers\RouteServiceProvider as ServiceProvider;
use Illuminate\Support\Facades\Route;

/** Rute aplikasi stateless di bawah /api, rute panel di bawah prefix admin (Routes/web.php). */
class RouteServiceProvider extends ServiceProvider
{
    protected $moduleNamespace = 'Modules\LuckyBox\Http\Controllers';

    public function map(): void
    {
        Route::prefix('api')
            ->middleware('api')
            ->namespace($this->moduleNamespace)
            ->group(module_path('LuckyBox', '/Routes/api.php'));

        Route::middleware('web')
            ->namespace($this->moduleNamespace)
            ->group(module_path('LuckyBox', '/Routes/web.php'));
    }
}
