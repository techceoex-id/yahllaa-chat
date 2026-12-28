<x-panel.page-head :title="__('family_center::feature.family_user_detail')" />

<div class="pnl-card">
    <table class="pnl-table">
        <tbody>
        <tr><th>{{ __('family_center::feature.user') }}</th><td>{{ optional($member->user)->name }} (UID: {{ optional($member->user)->uid }})</td></tr>
        <tr><th>{{ __('family_center::feature.family') }}</th><td>{{ optional($member->family)->name ?: '-' }}</td></tr>
        <tr><th>{{ __('family_center::feature.role') }}</th><td>{{ __('family_center::feature.role_' . \Modules\FamilyCenter\Services\FamilyCenterService::roleName((int) $member->role)) }}</td></tr>
        <tr><th>{{ __('family_center::feature.joined_at') }}</th><td>{{ $member->joined_at ?: $member->created_at }}</td></tr>
        <tr><th>{{ __('family_center::feature.level') }}</th><td>{{ optional(optional($member->family)->level)->name ?: __('family_center::feature.default_level') }}</td></tr>
        </tbody>
    </table>
</div>
<div>
    <a class="pnl-btn" href="{{ route('admin.family-users.index') }}">{{ __('family_center::feature.back') }}</a>
</div>
