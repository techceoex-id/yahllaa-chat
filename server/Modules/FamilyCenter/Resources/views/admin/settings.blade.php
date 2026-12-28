<x-panel.page-head :title="__('family_center::feature.settings_title')" :description="__('family_center::feature.settings_description')" />

<form action="{{ route('admin.family-settings.update') }}" method="POST">
    @csrf
    <x-panel.form-section :title="__('family_center::feature.settings_title')" :description="__('family_center::feature.settings_description')" icon="fas fa-users">
        <x-panel.field :label="__('family_center::feature.creation_price')" for="family_price" :hint="__('family_center::feature.creation_price_hint')">
            <input class="pnl-input" type="number" id="family_price" name="family_price"
                   min="0" max="{{ \Modules\FamilyCenter\Services\FamilyCenterSettings::PRICE_MAX }}" step="1"
                   value="{{ (int) $settings['family_price'] }}" required>
        </x-panel.field>
    </x-panel.form-section>
    <x-panel.save-bar attached :more="false" />
</form>
