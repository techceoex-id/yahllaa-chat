<?php

declare(strict_types=1);

namespace Modules\FamilyCenter\Http\Controllers\Admin;

use App\Admin\Controllers\MainController;
use Encore\Admin\Auth\Permission;
use Encore\Admin\Layout\Content;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Modules\FamilyCenter\Services\FamilyCenterSettings;

class FamilySettingController extends MainController
{
    public $permission_name = 'family-settings';

    public function index(Content $content)
    {
        Permission::check('browse-family-settings');

        return $content
            ->title(__('family_center::feature.settings_title'))
            ->body(view('family_center::admin.settings', ['settings' => FamilyCenterSettings::payload()]));
    }

    public function save(Request $request): RedirectResponse
    {
        Permission::check('edit-family-settings');
        $data = $request->validate([
            FamilyCenterSettings::KEY_PRICE => ['required', 'integer', 'min:0', 'max:' . FamilyCenterSettings::PRICE_MAX],
        ]);
        FamilyCenterSettings::save($data);

        return redirect()->route('admin.family-settings.index')->with('success', __('family_center::feature.settings_saved'));
    }
}
