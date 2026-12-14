<?php

use Illuminate\Support\Facades\Route;
use Modules\GamesUtd\Http\Controllers\CoinGameArchiveReportController;

Route::middleware(['admin'])->get('/coin-game-archive-report', [CoinGameArchiveReportController::class, 'htmlReport'])->name('coin-game-archive-report');
