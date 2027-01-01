<?php

declare(strict_types=1);

namespace Modules\EventWeeklyStar\Providers;

use Illuminate\Console\Scheduling\Schedule;
use Illuminate\Support\ServiceProvider;
use Modules\EventWeeklyStar\Console\WeeklyStarSettleCommand;
use Modules\EventWeeklyStar\Services\WeeklyStarService;
use Modules\Events\Support\EventHubCards;

class EventWeeklyStarServiceProvider extends ServiceProvider
{
    public function register(): void
    {
        $this->app->singleton(WeeklyStarService::class);
    }

    public function boot(): void
    {
        $dir = dirname(__DIR__);
        $this->loadMigrationsFrom($dir . '/Database/Migrations');
        $this->loadTranslationsFrom($dir . '/Resources/lang', 'eventweeklystar');
        $this->loadViewsFrom($dir . '/Resources/views', 'event_weekly_star');

        $this->commands([WeeklyStarSettleCommand::class]);

        $this->callAfterResolving(Schedule::class, function (Schedule $schedule): void {
            $schedule->command('weekly-star:settle')
                ->everyFiveMinutes()
                ->withoutOverlapping()
                ->runInBackground();
        });

        if (class_exists(EventHubCards::class)) {
            EventHubCards::register(
                'weekly_star',
                'events',
                10,
                'eventweeklystar::hub.title',
                'eventweeklystar::hub.subtitle',
                static fn (): ?array => WeeklyStarService::cardWindow()
            );
        }

        if (class_exists(\App\Support\BannerEventTargets::class)) {
            \App\Support\BannerEventTargets::announce(
                'weekly_star',
                'events',
                'eventweeklystar::hub.title',
                [\App\Support\BannerEventTargets::CAROUSEL, \App\Support\BannerEventTargets::SPLASH],
                static fn (object $banner): string => url('/events/weekly-star')
            );
        }
    }
}
