<?php

declare(strict_types=1);

use Illuminate\Support\Facades\Route;
use Modules\LuckyBox\Http\Controllers\Admin\BoxSettingController;
use Modules\LuckyBox\Http\Controllers\Admin\BoxTypeController;
use Modules\LuckyBox\Http\Controllers\Admin\BoxUseController;

Route::group(
    [
        'prefix' => config('admin.route.prefix'),
        'middleware' => ['web', 'admin', 'admin.access', 'adminIp', 'multiLanguage', 'admin.rbac'],
        'as' => config('admin.route.prefix') . '.',
    ],
    function (): void {
        Route::resource('lucky-boxes', BoxTypeController::class);
        Route::resource('lucky-box-uses', BoxUseController::class)->only(['index', 'show']);
        Route::get('lucky-box-settings', [BoxSettingController::class, 'index'])->name('lucky-box-settings.index');
        Route::post('lucky-box-settings', [BoxSettingController::class, 'save'])->name('lucky-box-settings.update');
    }
);
