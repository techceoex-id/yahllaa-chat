<?php

declare(strict_types=1);

use Illuminate\Support\Facades\Route;
use Modules\EventWeeklyStar\Http\Controllers\Admin\WeeklyStarController;
use Modules\EventWeeklyStar\Http\Controllers\WeeklyStarPageController;

Route::get('events/weekly-star', [WeeklyStarPageController::class, 'show'])->name('event-weekly-star.page');

Route::group(
    [
        'prefix' => config('admin.route.prefix'),
        'middleware' => ['web', 'admin', 'admin.access', 'adminIp', 'multiLanguage', 'admin.rbac'],
        'as' => config('admin.route.prefix') . '.',
    ],
    function (): void {
        Route::prefix('events/weekly-star')->name('weekly-star.')->group(function (): void {
            Route::get('/', [WeeklyStarController::class, 'index'])->name('index');
            Route::get('/create', [WeeklyStarController::class, 'create'])->name('create');
            Route::post('/', [WeeklyStarController::class, 'store'])->name('store');
            Route::get('/{id}/edit', [WeeklyStarController::class, 'edit'])->whereNumber('id')->name('edit');
            Route::put('/{id}', [WeeklyStarController::class, 'update'])->whereNumber('id')->name('update');
            Route::delete('/{id}', [WeeklyStarController::class, 'destroy'])->whereNumber('id')->name('destroy');
            Route::post('/{id}/settle', [WeeklyStarController::class, 'settle'])->whereNumber('id')->name('settle');
            Route::get('/{id}/awards', [WeeklyStarController::class, 'awards'])->whereNumber('id')->name('awards');
        });
    }
);
