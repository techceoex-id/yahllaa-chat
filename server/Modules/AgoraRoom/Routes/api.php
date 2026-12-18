<?php

use Illuminate\Support\Facades\Route;
use Modules\AgoraRoom\Http\Controllers\RoomController;

Route::middleware(['api', 'auth:sanctum'])->prefix('api/agora-room')->group(function () {
    Route::get('{room}/state', [RoomController::class, 'state']);
    Route::post('{room}/join', [RoomController::class, 'join']);
    Route::post('{room}/seat/take', [RoomController::class, 'take']);
    Route::post('{room}/seat/leave', [RoomController::class, 'leave']);
    Route::post('{room}/seat/move', [RoomController::class, 'move']);
    Route::post('{room}/seat/mute', [RoomController::class, 'mute']);
    Route::post('{room}/member/kick', [RoomController::class, 'kick']);
    Route::post('{room}/admin/add', [RoomController::class, 'addAdmin']);
    Route::post('{room}/admin/remove', [RoomController::class, 'removeAdmin']);
});
