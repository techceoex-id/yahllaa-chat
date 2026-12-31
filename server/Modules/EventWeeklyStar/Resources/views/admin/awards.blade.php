<x-panel.page-head :title="'Hadiah — ' . $edition->title" description="Daftar pemenang hadiah peringkat dan target pencapaian." />

@if (session('success'))
    <div class="pnl-card" style="border-left:4px solid #16a34a;color:#166534">{{ session('success') }}</div>
@endif

<div class="pnl-card">
    <div style="margin-bottom:10px">
        <a class="pnl-btn pnl-btn--sm" href="{{ route('admin.weekly-star.index') }}">Kembali</a>
        <a class="pnl-btn pnl-btn--sm" href="{{ route('admin.weekly-star.edit', $edition->id) }}">Edit Edisi</a>
    </div>
    <table class="pnl-table">
        <thead>
        <tr>
            <th>ID</th>
            <th>User</th>
            <th>Jenis</th>
            <th>Board</th>
            <th>Peringkat / Target</th>
            <th>Hadiah</th>
            <th>Coins</th>
            <th>Status</th>
            <th>Dibayar</th>
        </tr>
        </thead>
        <tbody>
        @forelse ($awards as $award)
            <tr>
                <td>{{ $award->id }}</td>
                <td>{{ optional($award->user)->name ?? ('User #' . $award->user_id) }} @if(optional($award->user)->uid) <span style="opacity:.6">(UID: {{ $award->user->uid }})</span> @endif</td>
                <td>{{ $award->kind === 'rank' ? 'Peringkat' : 'Target' }}</td>
                <td>{{ $award->board }}</td>
                <td>
                    @if ($award->kind === 'rank')
                        #{{ $award->rank_no }}
                    @else
                        {{ number_format((int) $award->target_value) }}
                    @endif
                </td>
                <td>{{ $award->prize_name }}</td>
                <td>{{ number_format((int) $award->coins) }}</td>
                <td>{{ $award->status }}</td>
                <td>{{ $award->paid_at ? $award->paid_at->format('d/m/Y H:i') : '-' }}</td>
            </tr>
        @empty
            <tr><td colspan="9">Belum ada hadiah yang dibayarkan. Hadiah otomatis diproses setelah event selesai.</td></tr>
        @endforelse
        </tbody>
    </table>
    <div style="margin-top:12px">{{ $awards->links() }}</div>
</div>
