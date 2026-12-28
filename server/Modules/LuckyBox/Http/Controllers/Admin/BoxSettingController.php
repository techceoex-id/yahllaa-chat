<?php

declare(strict_types=1);

namespace Modules\LuckyBox\Http\Controllers\Admin;

use App\Admin\Controllers\MainController;
use App\Services\Media\MediaTypeDetector;
use App\Services\Media\MediaUploader;
use App\Services\SettingsService;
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
            LuckyBoxSettings::KEY_BANNER_SVGA => ['nullable'],
            LuckyBoxSettings::KEY_BANNER_EXTRA => ['nullable'],
            'lucky_box_banner_svga_file' => ['nullable', 'file', 'max:' . (MediaUploader::MAX_SIZE_MB * 1024)],
            'lucky_box_banner_svga_reset' => ['nullable', 'boolean'],
        ]);

        $rawExtra = $request->input(LuckyBoxSettings::KEY_BANNER_EXTRA);
        if (is_array($rawExtra)) {
            $keys = is_array($rawExtra['keys'] ?? null) ? $rawExtra['keys'] : [];
            $values = is_array($rawExtra['values'] ?? null) ? $rawExtra['values'] : [];
            $extraMap = [];
            foreach ($keys as $index => $key) {
                $name = trim((string) $key);
                if ($name === '') {
                    continue;
                }
                $value = $values[$index] ?? '';
                $extraMap[$name] = trim((string) (is_scalar($value) ? $value : ''));
            }
            $data[LuckyBoxSettings::KEY_BANNER_EXTRA] = (string) json_encode((object) $extraMap, JSON_UNESCAPED_UNICODE);
        } else {
            $extra = trim((string) ($rawExtra ?? ''));
            if ($extra !== '') {
                $decoded = json_decode($extra, true);
                if (json_last_error() !== JSON_ERROR_NONE || ! is_array($decoded)) {
                    throw ValidationException::withMessages([
                        LuckyBoxSettings::KEY_BANNER_EXTRA => __('luckybox::feature.banner_extra_invalid'),
                    ]);
                }
            }
            $data[LuckyBoxSettings::KEY_BANNER_EXTRA] = $extra;
        }

        $settings = app(SettingsService::class);
        if (! empty($data['lucky_box_banner_svga_reset'])) {
            $settings->set(LuckyBoxSettings::KEY_BANNER_SVGA, '');
        } elseif ($request->hasFile('lucky_box_banner_svga_file')) {
            $file = $request->file('lucky_box_banner_svga_file');
            if (MediaTypeDetector::detect($file) !== 'svga') {
                throw ValidationException::withMessages([
                    'lucky_box_banner_svga_file' => __('luckybox::feature.banner_svga_invalid'),
                ]);
            }
            try {
                $uploaded = MediaUploader::upload($file);
            } catch (\Throwable $e) {
                throw ValidationException::withMessages([
                    'lucky_box_banner_svga_file' => __('luckybox::feature.banner_svga_invalid'),
                ]);
            }
            $settings->set(LuckyBoxSettings::KEY_BANNER_SVGA, (string) $uploaded['path']);
        }

        LuckyBoxSettings::save($data);

        return redirect()->route('admin.lucky-box-settings.index')->with('success', __('luckybox::feature.settings_saved'));
    }
}
