<?php

use App\Http\Controllers\MiniGame\ArcadeGameController;
use App\Http\Controllers\MiniGame\MiniGameController;
use Illuminate\Support\Facades\Route;

/*
 * Game milik sendiri (tanpa penyedia UTD). App membuka halaman game lewat katalog
 * All Games (tipe UTD Game) dan menambahkan ?uid=&token=&lang= ke URL-nya, jadi
 * token pengguna yang sama dipakai halaman ini untuk memotong dan membayar koin.
 */
Route::get('game/{slug}', [MiniGameController::class, 'page']);
Route::get('game/{slug}/me', [MiniGameController::class, 'me'])->middleware('throttle:120,1');
Route::post('game/{slug}/bet', [MiniGameController::class, 'bet'])->middleware('throttle:120,1');

/* Teen Patti & Food Wheel: saldo wallet Yahllaa Chat, taruhan dan hasil ronde di server. */
Route::prefix('mini-game/{game}')
    ->where('game', 'teenpatti|food-wheel')
    ->middleware('throttle:240,1')
    ->group(function (): void {
        Route::get('me', [ArcadeGameController::class, 'me']);
        Route::post('round', [ArcadeGameController::class, 'round']);
        Route::post('bet', [ArcadeGameController::class, 'bet']);
        Route::post('settle', [ArcadeGameController::class, 'settle']);
    });
