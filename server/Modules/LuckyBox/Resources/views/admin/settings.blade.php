<x-panel.page-head :title="__('luckybox::feature.settings_title')" :description="__('luckybox::feature.settings_description')" />

<form action="{{ route('admin.lucky-box-settings.update') }}" method="POST">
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

        <x-panel.field :label="__('luckybox::feature.banner_extra')" for="lucky_box_banner_extra" :hint="__('luckybox::feature.banner_extra_hint')">
            <textarea class="pnl-textarea" id="lucky_box_banner_extra" name="lucky_box_banner_extra" rows="4" dir="ltr">{{ $settings['banner_extra'] }}</textarea>
        </x-panel.field>
    </x-panel.form-section>
    <x-panel.save-bar attached :more="false" />
</form>
