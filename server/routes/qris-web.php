<?php

use App\Http\Controllers\QrisPayController;
use Illuminate\Support\Facades\Route;

/*
| The QRIS payment page the app opens: our own address, our own name. No auth — the coin_logs id
| in the path is the only key, and it grants nothing but a look at that one charge.
*/

Route::get('/pay/{id}', [QrisPayController::class, 'show'])->where('id', '[0-9]{1,18}');
Route::get('/pay/{id}/status', [QrisPayController::class, 'status'])->where('id', '[0-9]{1,18}');

// Manual DANA QRIS: the buyer's page, and the admin's two decisions.
Route::get('/bayar/{id}', [\App\Http\Controllers\DanaPayController::class, 'show'])->where('id', '[0-9]{1,18}');
Route::get('/bayar/{id}/qr', [\App\Http\Controllers\DanaPayController::class, 'qr'])->where('id', '[0-9]{1,18}');
Route::post('/bayar/{id}/sudah', [\App\Http\Controllers\DanaPayController::class, 'submit'])->where('id', '[0-9]{1,18}');
Route::get('/bayar/{id}/status', [\App\Http\Controllers\DanaPayController::class, 'status'])->where('id', '[0-9]{1,18}');

Route::group([
    'prefix' => config('admin.route.prefix', 'admin'),
    'middleware' => ['web', 'admin', 'adminIp', 'multiLanguage'],
], function () {
    Route::get('dana-orders', [\App\Http\Controllers\DanaAdminController::class, 'index']);
    Route::get('dana-requests', fn () => redirect('/admin/dana-orders'));
    Route::post('dana-orders/{id}/approve', [\App\Http\Controllers\DanaAdminController::class, 'approve'])->where('id', '[0-9]{1,18}');
    Route::post('dana-orders/{id}/reject', [\App\Http\Controllers\DanaAdminController::class, 'reject'])->where('id', '[0-9]{1,18}');
});
