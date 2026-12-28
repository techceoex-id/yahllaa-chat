<x-panel.page-head :title="$family->name" :description="__('family_center::feature.family_detail')" />

<div class="pnl-card">
    <div>
        @if ($family->image)
            <img src="{{ getImagePath($family->image) }}" alt="{{ $family->name }}">
        @endif
        <div>
            <div>{{ $family->name }}</div>
            <div>{{ __('family_center::feature.owner') }}: {{ optional($family->owner)->name }} (UID: {{ optional($family->owner)->uid }})</div>
            <div>{{ __('family_center::feature.level') }}: {{ optional($family->level)->name ?: __('family_center::feature.default_level') }} · {{ __('family_center::feature.experience') }}: {{ number_format((int) $family->experience) }}</div>
        </div>
    </div>
    @if ($family->intro)
        <div><strong>{{ __('family_center::feature.intro') }}:</strong> {{ $family->intro }}</div>
    @endif
    @if ($family->notice)
        <div><strong>{{ __('family_center::feature.notice') }}:</strong> {{ $family->notice }}</div>
    @endif
</div>

<div class="pnl-card">
    <h3>{{ __('family_center::feature.members') }} ({{ $family->members_count }})</h3>
    <table class="pnl-table">
        <thead>
        <tr>
            <th>ID</th>
            <th>{{ __('family_center::feature.user') }}</th>
            <th>{{ __('family_center::feature.role') }}</th>
            <th>{{ __('family_center::feature.joined_at') }}</th>
            <th></th>
        </tr>
        </thead>
        <tbody>
        @foreach ($family->members as $member)
            <tr>
                <td>{{ $member->id }}</td>
                <td>{{ optional($member->user)->name }} (UID: {{ optional($member->user)->uid }})</td>
                <td>{{ __('family_center::feature.role_' . \Modules\FamilyCenter\Services\FamilyCenterService::roleName((int) $member->role)) }}</td>
                <td>{{ $member->joined_at ?: $member->created_at }}</td>
                <td>
                    @if ((int) $member->role !== \Modules\FamilyCenter\Entities\FamilyMember::ROLE_OWNER)
                        <form action="{{ route('admin.families.set-role', [$family->id, $member->user_id]) }}" method="POST">
                            @csrf
                            <input type="hidden" name="role" value="{{ (int) $member->role === \Modules\FamilyCenter\Entities\FamilyMember::ROLE_ADMIN ? 'member' : 'admin' }}">
                            <button class="pnl-btn pnl-btn--sm" type="submit">{{ (int) $member->role === \Modules\FamilyCenter\Entities\FamilyMember::ROLE_ADMIN ? __('family_center::feature.make_member') : __('family_center::feature.make_admin') }}</button>
                        </form>
                        <form action="{{ route('admin.families.remove-member', [$family->id, $member->user_id]) }}" method="POST" onsubmit="return confirm('{{ __('family_center::feature.confirm_remove_member') }}')">
                            @csrf
                            <button class="pnl-btn pnl-btn--sm" type="submit">{{ __('family_center::feature.remove_member') }}</button>
                        </form>
                    @endif
                </td>
            </tr>
        @endforeach
        </tbody>
    </table>
</div>

<div>
    <a class="pnl-btn" href="{{ route('admin.families.index') }}">{{ __('family_center::feature.back') }}</a>
</div>
