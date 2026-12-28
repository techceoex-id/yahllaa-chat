<?php

declare(strict_types=1);

namespace Modules\LuckyBox\Http\Controllers\Admin;

use App\Admin\Controllers\MainController;
use Encore\Admin\Auth\Permission;
use Encore\Admin\Layout\Content;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\ValidationException;
use Modules\LuckyBox\Services\LuckyBoxSettings;

/** Layar pengaturan Lucky Box: durasi kotak Normal, persen biaya kotak Super, dan tempat ikon. */
class BoxSettingController extends MainController
{
    public $permission_name = 'lucky-box-settings';

    public function index(Content $content)
    {
        Permission::check('browse-lucky-box-settings');

        return $content
            ->title(__('luckybox::feature.settings_title'))
            ->body(view('luckybox::admin.settings', [
                'settings' => LuckyBoxSettings::payload(),
            ]));
    }

    public function save(Request $request): RedirectResponse
    {
        Permission::check('edit-lucky-box-settings');

        $data = $request->validate([
            LuckyBoxSettings::KEY_NORMAL_DURATION => ['required', 'integer', 'min:' . LuckyBoxSettings::NORMAL_DURATION_MIN, 'max:' . LuckyBoxSettings::NORMAL_DURATION_MAX],
            LuckyBoxSettings::KEY_SUPER_PERCENT => ['required', 'integer', 'min:' . LuckyBoxSettings::SUPER_PERCENT_MIN, 'max:' . LuckyBoxSettings::SUPER_PERCENT_MAX],
            LuckyBoxSettings::KEY_ICON_PLACE => ['required', 'string', 'in:' . implode(',', LuckyBoxSettings::ICON_PLACES)],
            LuckyBoxSettings::KEY_BANNER_ENABLED => ['required', 'integer', 'in:0,1'],
            LuckyBoxSettings::KEY_BANNER_ENTER_MS => ['required', 'integer', 'min:' . LuckyBoxSettings::BANNER_ENTER_MIN, 'max:' . LuckyBoxSettings::BANNER_ENTER_MAX],
            LuckyBoxSettings::KEY_BANNER_HOLD_MS => ['required', 'integer', 'min:' . LuckyBoxSettings::BANNER_HOLD_MIN, 'max:' . LuckyBoxSettings::BANNER_HOLD_MAX],
            LuckyBoxSettings::KEY_BANNER_EXIT_MS => ['required', 'integer', 'min:' . LuckyBoxSettings::BANNER_EXIT_MIN, 'max:' . LuckyBoxSettings::BANNER_EXIT_MAX],
            LuckyBoxSettings::KEY_BANNER_EXTRA => ['nullable', 'string'],
        ]);

        $extra = trim((string) ($data[LuckyBoxSettings::KEY_BANNER_EXTRA] ?? ''));
        if ($extra !== '') {
            $decoded = json_decode($extra, true);
            if (json_last_error() !== JSON_ERROR_NONE || ! is_array($decoded)) {
                throw ValidationException::withMessages([
                    LuckyBoxSettings::KEY_BANNER_EXTRA => __('luckybox::feature.banner_extra_invalid'),
                ]);
            }
        }

        LuckyBoxSettings::save($data);

        return redirect()->route('admin.lucky-box-settings.index')->with('success', __('luckybox::feature.settings_saved'));
    }
}
