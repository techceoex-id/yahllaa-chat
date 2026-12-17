<?php

use App\Http\Controllers\Api\UtdPageController;
use Illuminate\Support\Facades\Route;

// Dipakai AI Yahllaa untuk membaca halaman katalog UTD.
Route::get('/utd/read', [UtdPageController::class, 'read'])->middleware('throttle:60,1');
