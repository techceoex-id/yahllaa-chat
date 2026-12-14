<?php

use Illuminate\Support\Facades\Route;
use Modules\Mall\Http\Controllers\Api\BagSectionsController;
use Modules\Mall\Http\Controllers\Api\MallController;
use Modules\Mall\Http\Controllers\Api\MyStoreController;
use Modules\Mall\Http\Controllers\Api\PackController;
use Modules\Mall\Http\Controllers\Api\PrivacyPacksController;
use Modules\Mall\Http\Controllers\Api\ProfileFrameWareController;
use Modules\Mall\Http\Controllers\Api\WabbleController;

/*
 * The routes of the store: what is on sale of a kind, buying, sending as a gift, the best sellers, the user's
 * privacy-pack switches and the intro list. Loaded by MallServiceProvider inside the "api" prefix and group.
 */

Route::prefix(config('app.api_prefix'))->group(function () {
    Route::get('/image-intro/{id}', [PrivacyPacksController::class, 'imageIntro']);
});

Route::prefix(config('app.api_prefix'))->middleware(['auth:sanctum', 'checkLatestToken', 'generalBan', 'update.last.seen'])->group(function () {
    Route::prefix('mall')->middleware(['appFeatureEnable:mall'])->group(function () {
        Route::get('wares', [MallController::class, 'index']);
        Route::post('buy', [MallController::class, 'buyWare'])->middleware('idempotent:mall.buy_ware,headerless');
        Route::post('send', [MallController::class, 'sendWare'])->middleware('idempotent:mall.send_ware');
        Route::get('wabbleAll', [WabbleController::class, 'all']);
    });
});

// The bag.
Route::prefix(config('app.api_prefix'))->middleware(['auth:sanctum', 'checkLatestToken', 'generalBan', 'update.last.seen'])->group(function () {
    Route::prefix('user_info')->group(function () {
        Route::get('my_pack', [PackController::class, 'my_pack']);
        Route::post('use_pack_item', [PackController::class, 'usePackItem']);
        Route::post('takeOff', [PackController::class, 'takeOff']);
        Route::get('bag_sections', [BagSectionsController::class, 'index']);
    });
    Route::post('send_pack', [PackController::class, 'sendPack']);
    Route::get('profile-frame-wares', [ProfileFrameWareController::class, 'index']);
});

// The store's own read.
Route::prefix(config('app.api_prefix'))->group(function () {
    Route::middleware(['auth:sanctum', 'checkLatestToken', 'generalBan', 'update.last.seen'])->group(function () {
        Route::get('my-store', MyStoreController::class)->middleware('http.cache');
    });
});
