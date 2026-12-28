@php
    use Carbon\Carbon;
    $badge = fn (string $tone, string $text) => new \Illuminate\Support\HtmlString(\Illuminate\Support\Facades\Blade::render('<x-panel.badge :tone="$tone">{{ $text }}</x-panel.badge>', ['tone' => $tone, 'text' => $text]));
    $pickRows = $use->picks->map(function ($pick) use ($badge) {
        $marks = [];
        if ($pick->is_winner) {
            $marks[] = (string) $badge('success', __('luckybox::feature.pick_winner'));
        }
        if ($pick->is_biggest) {
            $marks[] = (string) $badge('warning', __('luckybox::feature.pick_biggest'));
        }

        return [
            'user_id' => $pick->user_id,
            'user' => optional($pick->user)->name ?? ('#' . $pick->user_id),
            'coins' => number_format((int) $pick->coins),
            'winner' => $marks !== [] ? new \Illuminate\Support\HtmlString(implode(' ', $marks)) : $badge('neutral', '-'),
        ];
    })->all();
@endphp

<x-panel.page-head :title="__('luckybox::feature.box_detail')" />

<x-panel.card :title="__('luckybox::feature.box_detail')" icon="fas fa-box-open">
    <x-panel.data-table
        :columns="['label' => __('luckybox::feature.name_label'), 'value' => '']"
        :rows="[
            ['label' => 'ID', 'value' => $use->id],
            ['label' => __('luckybox::feature.box_type'), 'value' => (int) $use->type === 0 ? __('luckybox::feature.type_normal') : __('luckybox::feature.type_super')],
            ['label' => __('luckybox::feature.owner'), 'value' => optional($use->user)->name ? $use->user->name . ' (UID: ' . $use->user->uid . ')' : ('#' . $use->user_id)],
            ['label' => __('luckybox::feature.venue'), 'value' => $use->venue_id ? '#' . $use->venue_id : __('luckybox::feature.arena')],
            ['label' => __('luckybox::feature.coins'), 'value' => number_format((int) $use->coins)],
            ['label' => __('luckybox::feature.catchers'), 'value' => (int) $use->used_num . '/' . (int) $use->users_num],
            ['label' => __('luckybox::feature.used'), 'value' => number_format((int) $use->used_coins)],
            ['label' => __('luckybox::feature.remaining'), 'value' => number_format((int) $use->unused_coins)],
            ['label' => __('luckybox::feature.status'), 'value' => (int) $use->is_closed === 1 ? __('luckybox::feature.status_closed') : ((int) $use->end_at < now()->timestamp ? __('luckybox::feature.status_expired') : __('luckybox::feature.status_active'))],
            ['label' => __('luckybox::feature.start_at'), 'value' => Carbon::createFromTimestamp((int) $use->start_at)->format('Y-m-d H:i:s')],
            ['label' => __('luckybox::feature.end_at'), 'value' => Carbon::createFromTimestamp((int) $use->end_at)->format('Y-m-d H:i:s')],
        ]"
        :per-page="[]" />
</x-panel.card>

<x-panel.card :title="__('luckybox::feature.picks_list')" icon="fas fa-users" class="mt-3">
    <x-panel.data-table
        :columns="['user_id' => ['label' => 'ID', 'num' => true], 'user' => __('luckybox::feature.owner'), 'coins' => __('luckybox::feature.pick_coins'), 'winner' => __('luckybox::feature.status')]"
        :rows="$pickRows"
        :per-page="[]"
        :empty-title="__('luckybox::feature.no_picks')" />
</x-panel.card>
