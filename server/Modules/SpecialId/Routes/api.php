<?php

declare(strict_types=1);

use Illuminate\Support\Facades\Route;
use Modules\SpecialId\Http\Controllers\Api\V1\SpecialIdController;

Route::middleware(['auth:sanctum', 'checkLatestToken', 'generalBan', 'update.last.seen'])
    ->prefix('v2/special-ids')
    ->group(function (): void {
        Route::get('/', [SpecialIdController::class, 'index']);
        Route::post('/wear', [SpecialIdController::class, 'wear']);
        Route::post('/take-off', [SpecialIdController::class, 'takeOff']);
        Route::post('/send', [SpecialIdController::class, 'send']);
        Route::post('/buy', [SpecialIdController::class, 'buy']);
    });
