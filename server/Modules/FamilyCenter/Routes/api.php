<?php

declare(strict_types=1);

use Illuminate\Support\Facades\Route;
use Modules\FamilyCenter\Http\Controllers\Api\FamilyController;

Route::middleware(['auth:sanctum', 'checkLatestToken', 'generalBan', 'update.last.seen'])
    ->prefix('families')
    ->group(function (): void {
        Route::get('/config', [FamilyController::class, 'config']);
        Route::get('/list', [FamilyController::class, 'index']);
        Route::get('/ranking', [FamilyController::class, 'ranking']);
        Route::get('/{id}', [FamilyController::class, 'show'])->whereNumber('id');
        Route::post('/create', [FamilyController::class, 'store']);
        Route::post('/{id}/update', [FamilyController::class, 'update'])->whereNumber('id');
        Route::post('/{id}/delete', [FamilyController::class, 'destroy'])->whereNumber('id');
        Route::post('/{id}/join', [FamilyController::class, 'join'])->whereNumber('id');
        Route::get('/{id}/requests', [FamilyController::class, 'requests'])->whereNumber('id');
        Route::post('/requests/{requestId}/accept', [FamilyController::class, 'accept'])->whereNumber('requestId');
        Route::post('/requests/{requestId}/reject', [FamilyController::class, 'reject'])->whereNumber('requestId');
        Route::post('/{id}/leave', [FamilyController::class, 'leave'])->whereNumber('id');
        Route::post('/{id}/members/add', [FamilyController::class, 'addMember'])->whereNumber('id');
        Route::post('/{id}/members/{userId}/remove', [FamilyController::class, 'removeMember'])->whereNumber('id')->whereNumber('userId');
        Route::post('/{id}/members/{userId}/role', [FamilyController::class, 'setRole'])->whereNumber('id')->whereNumber('userId');
        Route::post('/{id}/report', [FamilyController::class, 'report'])->whereNumber('id');
    });
