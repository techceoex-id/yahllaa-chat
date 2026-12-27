<?php

declare(strict_types=1);

use Illuminate\Support\Facades\Route;
use Modules\LuckyBox\Http\Controllers\Api\BoxController;

/* API aplikasi Lucky Box: /api/box/... (RouteServiceProvider memasang prefix api). */
Route::middleware(['auth:sanctum', 'checkLatestToken', 'generalBan', 'update.last.seen'])
    ->prefix('box')
    ->group(function (): void {
        Route::get('/config', [BoxController::class, 'config']);
        Route::get('/open', [BoxController::class, 'open']);
        Route::get('/history', [BoxController::class, 'history']);
        Route::post('/send', [BoxController::class, 'send']);
        Route::post('/pick', [BoxController::class, 'pick']);
    });
