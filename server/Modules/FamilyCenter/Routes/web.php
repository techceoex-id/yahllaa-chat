<?php

declare(strict_types=1);

use Illuminate\Support\Facades\Route;
use Modules\FamilyCenter\Http\Controllers\Admin\FamilyAdminController;
use Modules\FamilyCenter\Http\Controllers\Admin\FamilyLevelController;
use Modules\FamilyCenter\Http\Controllers\Admin\FamilyReportController;
use Modules\FamilyCenter\Http\Controllers\Admin\FamilySettingController;
use Modules\FamilyCenter\Http\Controllers\Admin\FamilyUserController;

Route::group(
    [
        'prefix' => config('admin.route.prefix'),
        'middleware' => ['web', 'admin', 'admin.access', 'adminIp', 'multiLanguage', 'admin.rbac'],
        'as' => config('admin.route.prefix') . '.',
    ],
    function (): void {
        Route::resource('families', FamilyAdminController::class);
        Route::post('families/{id}/members/{userId}/remove', [FamilyAdminController::class, 'removeMember'])->name('families.remove-member');
        Route::post('families/{id}/members/{userId}/role', [FamilyAdminController::class, 'setRole'])->name('families.set-role');
        Route::resource('family-levels', FamilyLevelController::class);
        Route::resource('family-users', FamilyUserController::class)->only(['index', 'show']);
        Route::resource('family-reports', FamilyReportController::class)->only(['index', 'show']);
        Route::get('family-settings', [FamilySettingController::class, 'index'])->name('family-settings.index');
        Route::post('family-settings', [FamilySettingController::class, 'save'])->name('family-settings.update');
    }
);
