<?php

declare(strict_types=1);

namespace Modules\LuckyBox\Providers;

use Illuminate\Console\Scheduling\Schedule;
use Illuminate\Support\ServiceProvider;
use Modules\LuckyBox\Console\CloseExpiredBoxes;
use Modules\LuckyBox\Services\LuckyBoxService;

class LuckyBoxServiceProvider extends ServiceProvider
{
    public function register(): void
    {
        $this->app->singleton(LuckyBoxService::class);
    }

    public function boot(): void
    {
        $dir = dirname(__DIR__);
        $this->loadMigrationsFrom($dir . '/Database/Migrations');
        $this->loadTranslationsFrom($dir . '/Resources/lang', 'luckybox');
        $this->loadViewsFrom($dir . '/Resources/views', 'luckybox');

        if ($this->app->runningInConsole()) {
            $this->commands([CloseExpiredBoxes::class]);
        }

        $this->app->booted(function (): void {
            $this->app->make(Schedule::class)->command('luckybox:close-expired')->everyFiveMinutes()->withoutOverlapping();
        });
    }
}
