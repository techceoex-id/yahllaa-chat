<?php

declare(strict_types=1);

use Illuminate\Support\Facades\Route;
use Modules\SpecialId\Http\Controllers\Admin\CategoryController;
use Modules\SpecialId\Http\Controllers\Admin\DedicateController;
use Modules\SpecialId\Http\Controllers\Admin\HistoryController;
use Modules\SpecialId\Http\Controllers\Admin\PlateController;
use Modules\SpecialId\Http\Controllers\Admin\WareController;

Route::group(
    [
        'prefix' => config('admin.route.prefix'),
        'middleware' => ['web', 'admin', 'admin.access', 'adminIp', 'multiLanguage', 'admin.rbac'],
        'as' => config('admin.route.prefix') . '.',
    ],
    function (): void {
        Route::resource('special-ids', WareController::class);
        Route::resource('special-id-categories', CategoryController::class);
        Route::resource('special-id-plates', PlateController::class);
        Route::resource('special-id-dedicate', DedicateController::class)->only(['index', 'store']);
        Route::resource('special-id-history', HistoryController::class)->only(['index']);
    }
);
