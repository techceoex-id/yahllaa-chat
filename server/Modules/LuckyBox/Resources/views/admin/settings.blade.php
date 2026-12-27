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
    <x-panel.save-bar attached :more="false" />
</form>
