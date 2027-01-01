<x-panel.page-head title="Weekly Star" description="Atur edisi Weekly Star, edisi spesial (mis. Tahun Baru), banner, aturan, hadiah peringkat, dan target pencapaian." />

@if (session('success'))
    <div class="pnl-card" style="border-left:4px solid #16a34a;color:#166534">{{ session('success') }}</div>
@endif
@if (isset($errors) && $errors->any())
    <div class="pnl-card" style="border-left:4px solid #dc2626;color:#991b1b">
        @foreach ($errors->all() as $error)
            <div>{{ $error }}</div>
        @endforeach
    </div>
@endif

<div class="pnl-card" style="display:flex;justify-content:space-between;align-items:center;gap:12px;flex-wrap:wrap">
    <div>
        <strong>Daftar Edisi</strong>
        <div style="font-size:12px;opacity:.7">Event otomatis berakhir sesuai tanggal dan hadiah dibayar oleh scheduler setiap 5 menit.</div>
    </div>
    <a class="pnl-btn pnl-btn--primary" href="{{ route('admin.weekly-star.create') }}">+ Tambah Edisi</a>
</div>

<div class="pnl-card">
    <table class="pnl-table">
        <thead>
        <tr>
            <th>ID</th>
            <th>Judul</th>
            <th>Periode</th>
            <th>Status</th>
            <th>Hadiah</th>
            <th>Settle</th>
            <th>Aksi</th>
        </tr>
        </thead>
        <tbody>
        @forelse ($editions as $edition)
            <tr>
                <td>{{ $edition->id }}</td>
                <td>
                    <strong>{{ $edition->title }}</strong>
                    @if ($edition->subtitle)
                        <div style="font-size:12px;opacity:.7">{{ $edition->subtitle }}</div>
                    @endif
                </td>
                <td style="font-size:12px">
                    {{ $edition->start_at ? $edition->start_at->copy()->setTimezone('Asia/Jakarta')->format('d/m/Y H:i') : '-' }}<br>
                    s/d {{ $edition->end_at ? $edition->end_at->copy()->setTimezone('Asia/Jakarta')->format('d/m/Y H:i') : '-' }}
                </td>
                <td>{{ $edition->status === 'active' ? 'Aktif' : 'Nonaktif' }}</td>
                <td style="font-size:12px">
                    Peringkat: {{ $edition->rank_prizes_count }}<br>
                    Target: {{ $edition->target_prizes_count }}<br>
                    Award: {{ $edition->awards_count }}
                </td>
                <td style="font-size:12px">
                    @if ($edition->settled_at)
                        Selesai {{ $edition->settled_at->format('d/m H:i') }}
                    @else
                        Belum
                    @endif
                </td>
                <td>
                    <div style="display:flex;gap:6px;flex-wrap:wrap">
                        <a class="pnl-btn pnl-btn--sm" href="{{ route('admin.weekly-star.edit', $edition->id) }}">Edit</a>
                        <a class="pnl-btn pnl-btn--sm" href="{{ route('admin.weekly-star.awards', $edition->id) }}">Hadiah</a>
                        <a class="pnl-btn pnl-btn--sm" target="_blank" href="{{ url('/events/weekly-star?edition=' . $edition->id) }}">Lihat</a>
                        <form method="POST" action="{{ route('admin.weekly-star.settle', $edition->id) }}" onsubmit="return confirm('Settle dan bayar hadiah edisi ini sekarang?')">
                            @csrf
                            <button class="pnl-btn pnl-btn--sm" type="submit">Settle</button>
                        </form>
                        <form method="POST" action="{{ route('admin.weekly-star.destroy', $edition->id) }}" onsubmit="return confirm('Hapus edisi ini?')">
                            @csrf
                            @method('DELETE')
                            <button class="pnl-btn pnl-btn--sm" type="submit">Hapus</button>
                        </form>
                    </div>
                </td>
            </tr>
        @empty
            <tr><td colspan="7">Belum ada edisi Weekly Star. Klik "Tambah Edisi" untuk membuat edisi pertama atau edisi spesial Tahun Baru.</td></tr>
        @endforelse
        </tbody>
    </table>
</div>
