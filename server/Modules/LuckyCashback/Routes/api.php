<?php

use Illuminate\Support\Facades\Route;
use Modules\LuckyCashback\Http\Controllers\Api\LuckyCashbackController;

/*
| API routes of the lucky cashback add-on. Loaded by LuckyCashbackServiceProvider inside the "api" prefix and middleware group, with
| the same guards the gifts put on their own send. A combo is a burst of sends, so the send has its own limit per user and per IP (RateLimiter 'lucky_cashback'); a repeated
| request is answered once by its `key` (the unique (sender, key) of the rounds table).
*/

Route::prefix(config('app.api_prefix'))->group(function () {
    Route::middleware(['auth:sanctum', 'checkLatestToken', 'generalBan', 'update.last.seen'])->group(function () {
        Route::prefix('lucky-cashback')->group(function () {
            Route::get('/config', [LuckyCashbackController::class, 'config']);
            Route::get('/history', [LuckyCashbackController::class, 'history']);
            Route::post('/send', [LuckyCashbackController::class, 'send'])->middleware(['banned:send_gift', 'throttle:lucky_cashback'])->withoutMiddleware(['throttle:api']);
        });
    });
});
