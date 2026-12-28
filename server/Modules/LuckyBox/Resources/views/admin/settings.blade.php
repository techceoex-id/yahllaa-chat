<x-panel.page-head :title="__('luckybox::feature.settings_title')" :description="__('luckybox::feature.settings_description')" />

<form action="{{ route('admin.lucky-box-settings.update') }}" method="POST" enctype="multipart/form-data">
    @csrf
    <x-panel.form-section :title="__('luckybox::feature.settings_title')" :description="__('luckybox::feature.settings_description')" icon="fas fa-gift">
        <x-panel.field :label="__('luckybox::feature.normal_duration')" for="lucky_box_normal_duration_hours" :hint="__('luckybox::feature.normal_duration_hint')">
            <input class="pnl-input" type="number" id="lucky_box_normal_duration_hours" name="lucky_box_normal_duration_hours"
                   min="1" max="168" step="1" value="{{ (int) $settings['normal_duration_hours'] }}" required>
        </x-panel.field>

        <x-panel.field :label="__('luckybox::feature.super_percent')" for="lucky_box_super_percent" :hint="__('luckybox::feature.super_percent_hint')">
            <input class="pnl-input" type="number" id="lucky_box_super_percent" name="lucky_box_super_percent"
                   min="0" max="90" step="1" value="{{ (int) $settings['super_percent'] }}" required>
        </x-panel.field>

        <x-panel.field :label="__('luckybox::feature.icon_place')" for="lucky_box_icon_place" :hint="__('luckybox::feature.icon_place_hint')">
            <div class="pnl-selectwrap">
                <select class="pnl-select" id="lucky_box_icon_place" name="lucky_box_icon_place">
                    @foreach (['arena' => __('luckybox::feature.place_arena'), 'room' => __('luckybox::feature.place_room'), 'both' => __('luckybox::feature.place_both')] as $value => $label)
                        <option value="{{ $value }}" @selected($settings['icon_place'] === $value)>{{ $label }}</option>
                    @endforeach
                </select>
            </div>
        </x-panel.field>
    </x-panel.form-section>

    <x-panel.form-section :title="__('luckybox::feature.banner_developer_title')" :description="__('luckybox::feature.banner_developer_description')" icon="fas fa-code">
        <x-panel.field :label="__('luckybox::feature.banner_enabled')" for="lucky_box_banner_enabled" :hint="__('luckybox::feature.banner_enabled_hint')">
            <div class="pnl-selectwrap">
                <select class="pnl-select" id="lucky_box_banner_enabled" name="lucky_box_banner_enabled">
                    <option value="1" @selected((int) $settings['banner_enabled'] === 1)>{{ __('luckybox::feature.yes') }}</option>
                    <option value="0" @selected((int) $settings['banner_enabled'] === 0)>{{ __('luckybox::feature.no') }}</option>
                </select>
            </div>
        </x-panel.field>

        <x-panel.field :label="__('luckybox::feature.banner_enter_ms')" for="lucky_box_banner_enter_ms" :hint="__('luckybox::feature.banner_timing_hint')">
            <input class="pnl-input" type="number" id="lucky_box_banner_enter_ms" name="lucky_box_banner_enter_ms"
                   min="{{ \Modules\LuckyBox\Services\LuckyBoxSettings::BANNER_ENTER_MIN }}" max="{{ \Modules\LuckyBox\Services\LuckyBoxSettings::BANNER_ENTER_MAX }}" step="50"
                   value="{{ (int) $settings['banner_enter_ms'] }}" required>
        </x-panel.field>

        <x-panel.field :label="__('luckybox::feature.banner_hold_ms')" for="lucky_box_banner_hold_ms" :hint="__('luckybox::feature.banner_hold_hint')">
            <input class="pnl-input" type="number" id="lucky_box_banner_hold_ms" name="lucky_box_banner_hold_ms"
                   min="{{ \Modules\LuckyBox\Services\LuckyBoxSettings::BANNER_HOLD_MIN }}" max="{{ \Modules\LuckyBox\Services\LuckyBoxSettings::BANNER_HOLD_MAX }}" step="100"
                   value="{{ (int) $settings['banner_hold_ms'] }}" required>
        </x-panel.field>

        <x-panel.field :label="__('luckybox::feature.banner_exit_ms')" for="lucky_box_banner_exit_ms" :hint="__('luckybox::feature.banner_timing_hint')">
            <input class="pnl-input" type="number" id="lucky_box_banner_exit_ms" name="lucky_box_banner_exit_ms"
                   min="{{ \Modules\LuckyBox\Services\LuckyBoxSettings::BANNER_EXIT_MIN }}" max="{{ \Modules\LuckyBox\Services\LuckyBoxSettings::BANNER_EXIT_MAX }}" step="50"
                   value="{{ (int) $settings['banner_exit_ms'] }}" required>
        </x-panel.field>

        <x-panel.field :label="__('luckybox::feature.banner_feature_key')" for="lucky_box_banner_feature_key" :hint="__('luckybox::feature.banner_feature_key_hint')">
            <input class="pnl-input" type="text" id="lucky_box_banner_feature_key" value="luckybox.banner" readonly>
        </x-panel.field>

        @php
            $bannerExtra = [];
            $decodedExtra = json_decode((string) $settings['banner_extra'], true);
            if (is_array($decodedExtra)) {
                $bannerExtra = $decodedExtra;
            }
            if ($bannerExtra === []) {
                $bannerExtra = ['head' => 'avatar', 'Text1' => 'text'];
            }
        @endphp

        <x-panel.field :label="__('luckybox::feature.banner_svga')" for="lucky_box_banner_svga_file" :hint="__('luckybox::feature.banner_svga_hint')" :error="isset($errors) ? $errors->first('lucky_box_banner_svga_file') : null">
            @if ($settings['banner_svga'] !== '')
                <div style="margin-bottom:8px">
                    <a href="{{ $settings['banner_svga_url'] }}" target="_blank" rel="noopener" dir="ltr">{{ $settings['banner_svga'] }}</a>
                </div>
            @else
                <div class="pnl-hint" style="margin-bottom:8px">{{ __('luckybox::feature.banner_svga_empty') }}</div>
            @endif
            <input class="pnl-input" type="file" id="lucky_box_banner_svga_file" name="lucky_box_banner_svga_file" accept=".svga">
            @if ($settings['banner_svga'] !== '')
                <label style="display:flex;align-items:center;gap:8px;margin-top:8px">
                    <input type="checkbox" name="lucky_box_banner_svga_reset" value="1">
                    <span>{{ __('luckybox::feature.banner_svga_reset') }}</span>
                </label>
            @endif
        </x-panel.field>

        <x-panel.field :label="__('luckybox::feature.banner_extra')" :hint="__('luckybox::feature.banner_extra_hint')">
            <table class="pnl-table pnl-kv" id="lucky_box_banner_extra_table">
                <thead>
                <tr>
                    <th>{{ __('luckybox::feature.key') }}</th>
                    <th>{{ __('luckybox::feature.value') }}</th>
                    <th class="w-act"></th>
                </tr>
                </thead>
                <tbody>
                @foreach ($bannerExtra as $extraKey => $extraValue)
                    <tr>
                        <td data-label="{{ __('luckybox::feature.key') }}">
                            <input class="pnl-input" name="lucky_box_banner_extra[keys][]" value="{{ $extraKey }}" aria-label="{{ __('luckybox::feature.key') }}">
                        </td>
                        <td data-label="{{ __('luckybox::feature.value') }}">
                            <input class="pnl-input" name="lucky_box_banner_extra[values][]" value="{{ is_scalar($extraValue) ? $extraValue : json_encode($extraValue) }}" aria-label="{{ __('luckybox::feature.value') }}">
                        </td>
                        <td class="w-act">
                            <button type="button" class="pnl-btn pnl-btn--sm js-luckybox-extra-remove"><i class="fa fa-trash"></i> {{ __('luckybox::feature.remove') }}</button>
                        </td>
                    </tr>
                @endforeach
                </tbody>
                <tfoot>
                <tr>
                    <td colspan="3">
                        <button type="button" class="pnl-btn pnl-btn--sm pnl-btn--primary" id="lucky_box_banner_extra_add"><i class="fa fa-plus"></i> {{ __('luckybox::feature.add') }}</button>
                    </td>
                </tr>
                </tfoot>
            </table>
            <template id="lucky_box_banner_extra_tpl">
                <tr>
                    <td data-label="{{ __('luckybox::feature.key') }}">
                        <input class="pnl-input" name="lucky_box_banner_extra[keys][]" value="" aria-label="{{ __('luckybox::feature.key') }}">
                    </td>
                    <td data-label="{{ __('luckybox::feature.value') }}">
                        <input class="pnl-input" name="lucky_box_banner_extra[values][]" value="" aria-label="{{ __('luckybox::feature.value') }}">
                    </td>
                    <td class="w-act">
                        <button type="button" class="pnl-btn pnl-btn--sm js-luckybox-extra-remove"><i class="fa fa-trash"></i> {{ __('luckybox::feature.remove') }}</button>
                    </td>
                </tr>
            </template>
        </x-panel.field>
    </x-panel.form-section>
    <x-panel.save-bar attached :more="false" />
</form>

<script>
    (function () {
        var table = document.getElementById('lucky_box_banner_extra_table');
        var add = document.getElementById('lucky_box_banner_extra_add');
        var tpl = document.getElementById('lucky_box_banner_extra_tpl');
        if (!table || !add || !tpl) return;
        add.addEventListener('click', function () {
            var row = tpl.content.firstElementChild.cloneNode(true);
            table.querySelector('tbody').appendChild(row);
        });
        table.addEventListener('click', function (event) {
            var button = event.target.closest('.js-luckybox-extra-remove');
            if (!button) return;
            var row = button.closest('tr');
            if (row) row.remove();
        });
    })();
</script>
