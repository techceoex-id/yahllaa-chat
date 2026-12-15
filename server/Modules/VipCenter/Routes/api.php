<?php

declare(strict_types=1);

use Illuminate\Support\Facades\Route;
use Modules\VipCenter\Http\Controllers\Api\VipController;

Route::middleware(['auth:sanctum', 'checkLatestToken', 'generalBan', 'update.last.seen'])
    ->prefix('v2/vip')
    ->group(function (): void {
        Route::get('/', [VipController::class, 'index']);
        Route::post('/buy', [VipController::class, 'buy']);
        Route::post('/activate', [VipController::class, 'activate']);
        Route::post('/stop', [VipController::class, 'stop']);
        Route::post('/gift', [VipController::class, 'gift']);
    });

// The app's VIP page asks under /v1 (VipEndPoints.base); the module answers under /v2. The same controller serves both so an installed app keeps
// working: the page, buying, gifting, wearing and the on/off switch.
Route::middleware(['auth:sanctum', 'checkLatestToken', 'generalBan', 'update.last.seen'])
    ->prefix('v1/vip')
    ->group(function (): void {
        Route::get('/', [VipController::class, 'index']);
        Route::post('/buy', [VipController::class, 'buy']);
        Route::post('/gift', [VipController::class, 'gift']);
        Route::post('/wear', [VipController::class, 'activate']);
        Route::post('/switch', function (\Illuminate\Http\Request $request) {
            return $request->boolean('on', true)
                ? app(VipController::class)->activate($request)
                : app(VipController::class)->stop($request);
        });
        Route::get('/gifts', [VipController::class, 'index']);
        Route::get('/bag', [VipController::class, 'index']);
        Route::get('/settings', [VipController::class, 'index']);
    });
