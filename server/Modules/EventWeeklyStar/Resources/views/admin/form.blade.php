@php
    $rankPrizes = old('rank_prizes', $edition->exists ? $edition->rankPrizes->map(fn ($p) => [
        'board' => $p->board,
        'rank_from' => $p->rank_from,
        'rank_to' => $p->rank_to,
        'prize_name' => $p->prize_name,
        'coins' => $p->coins,
        'ware_id' => $p->ware_id,
        'ware_days' => $p->ware_days,
        'description' => $p->description,
    ])->all() : [['board' => 'sender', 'rank_from' => 1, 'rank_to' => 1, 'prize_name' => 'Top 1', 'coins' => 0, 'ware_id' => '', 'ware_days' => '', 'description' => '']]);
    $targetPrizes = old('target_prizes', $edition->exists ? $edition->targetPrizes->map(fn ($p) => [
        'board' => $p->board,
        'target_value' => $p->target_value,
        'prize_name' => $p->prize_name,
        'coins' => $p->coins,
        'ware_id' => $p->ware_id,
        'ware_days' => $p->ware_days,
        'description' => $p->description,
    ])->all() : []);
    $selectedGifts = array_map('intval', old('gift_ids', $edition->gift_ids ?? []));
    $wareList = $wares ?? [];
    $wareTypes = [4 => 'Frame Avatar', 5 => 'Bubble Chat', 6 => 'Entrance', 28 => 'Profile Frame'];
    $wareJson = collect($wareList)->map(fn ($w) => ['id' => (int) $w->id, 'name' => (string) $w->name, 'type' => (int) $w->type, 'expire' => (int) $w->expire])->values()->all();
@endphp

<x-panel.page-head :title="$edition->exists ? 'Edit Edisi Weekly Star' : 'Tambah Edisi Weekly Star'" description="Edisi bisa berupa Weekly Star biasa atau edisi spesial seperti Tahun Baru." />

@if (isset($errors) && $errors->any())
    <div class="pnl-card" style="border-left:4px solid #dc2626;color:#991b1b">
        @foreach ($errors->all() as $error)
            <div>{{ $error }}</div>
        @endforeach
    </div>
@endif

<form method="POST" enctype="multipart/form-data"
      action="{{ $edition->exists ? route('admin.weekly-star.update', $edition->id) : route('admin.weekly-star.store') }}">
    @csrf
    @if ($edition->exists)
        @method('PUT')
    @endif

    <div class="pnl-card">
        <h3>Informasi Edisi</h3>
        <div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(220px,1fr));gap:12px">
            <label>Judul edisi *
                <input class="form-control" name="title" value="{{ old('title', $edition->title) }}" required maxlength="150" placeholder="Weekly Star / Weekly Star Special Tahun Baru">
            </label>
            <label>Subjudul
                <input class="form-control" name="subtitle" value="{{ old('subtitle', $edition->subtitle) }}" maxlength="255" placeholder="Contoh: Edisi Spesial Tahun Baru 2027">
            </label>
            <label>Status
                <select class="form-control" name="status">
                    <option value="active" @selected(old('status', $edition->status) === 'active')>Aktif</option>
                    <option value="inactive" @selected(old('status', $edition->status) === 'inactive')>Nonaktif</option>
                </select>
            </label>
            <label>Mulai (WIB) *
                <input class="form-control" type="datetime-local" name="start_at" value="{{ old('start_at', $edition->start_at ? $edition->start_at->copy()->setTimezone('Asia/Jakarta')->format('Y-m-d\TH:i') : '') }}" required>
            </label>
            <label>Selesai (WIB) *
                <input class="form-control" type="datetime-local" name="end_at" value="{{ old('end_at', $edition->end_at ? $edition->end_at->copy()->setTimezone('Asia/Jakarta')->format('Y-m-d\TH:i') : '') }}" required>
            </label>
            <label>Banner URL
                <input class="form-control" name="banner_url" value="{{ old('banner_url', $edition->banner_url) }}" maxlength="500" placeholder="https://... atau kosongkan">
            </label>
            <label>Upload Banner (gambar)
                <input class="form-control" type="file" name="banner_file" accept="image/*">
            </label>
        </div>
        @if ($edition->banner_url)
            <div style="margin-top:10px">
                <div style="font-size:12px;opacity:.7">Banner saat ini:</div>
                <img src="{{ str_starts_with($edition->banner_url, 'http') ? $edition->banner_url : asset($edition->banner_url) }}" alt="Banner" style="max-width:320px;max-height:160px;border-radius:8px">
            </div>
        @endif
    </div>

    <div class="pnl-card">
        <h3>Gift yang Dihitung</h3>
        <div style="font-size:12px;opacity:.75;margin-bottom:8px">Pilih gift yang masuk perhitungan. Kosongkan untuk menghitung semua gift.</div>
        <select class="form-control" name="gift_ids[]" multiple size="8" style="min-height:160px">
            @foreach ($gifts as $gift)
                <option value="{{ $gift->id }}" @selected(in_array((int) $gift->id, $selectedGifts, true))>
                    #{{ $gift->id }} — {{ $gift->name }} ({{ number_format((int) $gift->price) }})
                </option>
            @endforeach
        </select>
    </div>

    <div class="pnl-card">
        <h3>Aturan / Rules</h3>
        <div style="display:grid;grid-template-columns:1fr;gap:10px">
            <label>Rules Bahasa Indonesia
                <textarea class="form-control" name="rules_id" rows="5">{{ old('rules_id', $edition->rules_id) }}</textarea>
            </label>
            <label>Rules English
                <textarea class="form-control" name="rules_en" rows="4">{{ old('rules_en', $edition->rules_en) }}</textarea>
            </label>
            <label>Rules Arabic
                <textarea class="form-control" name="rules_ar" rows="3" dir="rtl">{{ old('rules_ar', $edition->rules_ar) }}</textarea>
            </label>
        </div>
    </div>

    <div class="pnl-card">
        <h3>Hadiah Peringkat (Top 1, Top 2, dst)</h3>
        <div style="font-size:12px;opacity:.75;margin-bottom:8px">
            Pilih board Pengirim/Penerima/Keduanya. Hadiah bisa berupa <strong>coins</strong>, <strong>item Store</strong> (frame, bubble, entrance, profile frame), atau keduanya.
            Durasi item kosongkan untuk memakai durasi default produk.
        </div>
        <div id="rank-prizes">
            @foreach ($rankPrizes as $i => $row)
                <div class="prize-row" style="display:flex;flex-wrap:wrap;gap:8px;margin-bottom:8px;align-items:center">
                    <select class="form-control" style="flex:1 1 110px" name="rank_prizes[{{ $i }}][board]">
                        <option value="sender" @selected(($row['board'] ?? 'sender') === 'sender')>Pengirim</option>
                        <option value="receiver" @selected(($row['board'] ?? '') === 'receiver')>Penerima</option>
                        <option value="both" @selected(($row['board'] ?? '') === 'both')>Keduanya</option>
                    </select>
                    <input class="form-control" style="flex:1 1 70px" type="number" min="1" name="rank_prizes[{{ $i }}][rank_from]" value="{{ $row['rank_from'] ?? 1 }}" placeholder="Dari">
                    <input class="form-control" style="flex:1 1 70px" type="number" min="1" name="rank_prizes[{{ $i }}][rank_to]" value="{{ $row['rank_to'] ?? 1 }}" placeholder="Sampai">
                    <input class="form-control" style="flex:1 1 140px" name="rank_prizes[{{ $i }}][prize_name]" value="{{ $row['prize_name'] ?? '' }}" placeholder="Nama hadiah">
                    <input class="form-control" style="flex:1 1 90px" type="number" min="0" name="rank_prizes[{{ $i }}][coins]" value="{{ $row['coins'] ?? 0 }}" placeholder="Coins">
                    <select class="form-control" style="flex:2 1 220px" name="rank_prizes[{{ $i }}][ware_id]">
                        <option value="">— Tanpa item Store —</option>
                        @foreach ($wareList as $ware)
                            <option value="{{ $ware->id }}" @selected((int) ($row['ware_id'] ?? 0) === (int) $ware->id)>
                                #{{ $ware->id }} — {{ $ware->name }} [{{ $wareTypes[(int) $ware->type] ?? 'Store' }}, default {{ (int) $ware->expire }} hari]
                            </option>
                        @endforeach
                    </select>
                    <input class="form-control" style="flex:1 1 100px" type="number" min="1" name="rank_prizes[{{ $i }}][ware_days]" value="{{ $row['ware_days'] ?? '' }}" placeholder="Hari (opsional)">
                    <input class="form-control" style="flex:1 1 160px" name="rank_prizes[{{ $i }}][description]" value="{{ $row['description'] ?? '' }}" placeholder="Keterangan (opsional)">
                    <button type="button" class="pnl-btn pnl-btn--sm" onclick="this.closest('.prize-row').remove()">×</button>
                </div>
            @endforeach
        </div>
        <button type="button" class="pnl-btn pnl-btn--sm" onclick="addRankRow()">+ Tambah Hadiah Peringkat</button>
    </div>

    <div class="pnl-card">
        <h3>Target Pencapaian</h3>
        <div style="font-size:12px;opacity:.75;margin-bottom:8px">User yang mencapai total nilai gift tertentu (pada board pengirim/penerima) mendapatkan hadiah coins dan/atau item Store. Contoh: target 1.000.000 dapat frame Store.</div>
        <div id="target-prizes">
            @foreach ($targetPrizes as $i => $row)
                <div class="prize-row" style="display:flex;flex-wrap:wrap;gap:8px;margin-bottom:8px;align-items:center">
                    <select class="form-control" style="flex:1 1 110px" name="target_prizes[{{ $i }}][board]">
                        <option value="sender" @selected(($row['board'] ?? 'sender') === 'sender')>Pengirim</option>
                        <option value="receiver" @selected(($row['board'] ?? '') === 'receiver')>Penerima</option>
                        <option value="both" @selected(($row['board'] ?? '') === 'both')>Keduanya</option>
                    </select>
                    <input class="form-control" style="flex:1 1 120px" type="number" min="1" name="target_prizes[{{ $i }}][target_value]" value="{{ $row['target_value'] ?? '' }}" placeholder="Target nilai">
                    <input class="form-control" style="flex:1 1 140px" name="target_prizes[{{ $i }}][prize_name]" value="{{ $row['prize_name'] ?? '' }}" placeholder="Nama hadiah target">
                    <input class="form-control" style="flex:1 1 90px" type="number" min="0" name="target_prizes[{{ $i }}][coins]" value="{{ $row['coins'] ?? 0 }}" placeholder="Coins">
                    <select class="form-control" style="flex:2 1 220px" name="target_prizes[{{ $i }}][ware_id]">
                        <option value="">— Tanpa item Store —</option>
                        @foreach ($wareList as $ware)
                            <option value="{{ $ware->id }}" @selected((int) ($row['ware_id'] ?? 0) === (int) $ware->id)>
                                #{{ $ware->id }} — {{ $ware->name }} [{{ $wareTypes[(int) $ware->type] ?? 'Store' }}, default {{ (int) $ware->expire }} hari]
                            </option>
                        @endforeach
                    </select>
                    <input class="form-control" style="flex:1 1 100px" type="number" min="1" name="target_prizes[{{ $i }}][ware_days]" value="{{ $row['ware_days'] ?? '' }}" placeholder="Hari (opsional)">
                    <input class="form-control" style="flex:1 1 160px" name="target_prizes[{{ $i }}][description]" value="{{ $row['description'] ?? '' }}" placeholder="Keterangan (opsional)">
                    <button type="button" class="pnl-btn pnl-btn--sm" onclick="this.closest('.prize-row').remove()">×</button>
                </div>
            @endforeach
        </div>
        <button type="button" class="pnl-btn pnl-btn--sm" onclick="addTargetRow()">+ Tambah Target Pencapaian</button>
    </div>

    <div style="display:flex;gap:10px;margin-bottom:30px">
        <button class="pnl-btn pnl-btn--primary" type="submit">Simpan</button>
        <a class="pnl-btn" href="{{ route('admin.weekly-star.index') }}">Kembali</a>
    </div>
</form>

<script>
const wareList = {!! json_encode($wareJson) !!};
const wareTypeLabels = {4: 'Frame Avatar', 5: 'Bubble Chat', 6: 'Entrance', 28: 'Profile Frame'};
let rankIndex = {{ count($rankPrizes) }};
let targetIndex = {{ count($targetPrizes) }};
function wareOptionsHtml() {
    let html = '<option value="">— Tanpa item Store —</option>';
    wareList.forEach(function (w) {
        html += '<option value="' + w.id + '">#' + w.id + ' — ' + w.name.replace(/</g, '&lt;') + ' [' + (wareTypeLabels[w.type] || 'Store') + ', default ' + w.expire + ' hari]</option>';
    });
    return html;
}
function addRankRow() {
    const i = rankIndex++;
    const html = '<div class="prize-row" style="display:flex;flex-wrap:wrap;gap:8px;margin-bottom:8px;align-items:center">'
        + '<select class="form-control" style="flex:1 1 110px" name="rank_prizes[' + i + '][board]"><option value="sender">Pengirim</option><option value="receiver">Penerima</option><option value="both">Keduanya</option></select>'
        + '<input class="form-control" style="flex:1 1 70px" type="number" min="1" name="rank_prizes[' + i + '][rank_from]" value="1" placeholder="Dari">'
        + '<input class="form-control" style="flex:1 1 70px" type="number" min="1" name="rank_prizes[' + i + '][rank_to]" value="1" placeholder="Sampai">'
        + '<input class="form-control" style="flex:1 1 140px" name="rank_prizes[' + i + '][prize_name]" placeholder="Nama hadiah">'
        + '<input class="form-control" style="flex:1 1 90px" type="number" min="0" name="rank_prizes[' + i + '][coins]" value="0" placeholder="Coins">'
        + '<select class="form-control" style="flex:2 1 220px" name="rank_prizes[' + i + '][ware_id]">' + wareOptionsHtml() + '</select>'
        + '<input class="form-control" style="flex:1 1 100px" type="number" min="1" name="rank_prizes[' + i + '][ware_days]" placeholder="Hari (opsional)">'
        + '<input class="form-control" style="flex:1 1 160px" name="rank_prizes[' + i + '][description]" placeholder="Keterangan (opsional)">'
        + '<button type="button" class="pnl-btn pnl-btn--sm" onclick="this.parentNode.remove()">×</button></div>';
    document.getElementById('rank-prizes').insertAdjacentHTML('beforeend', html);
}
function addTargetRow() {
    const i = targetIndex++;
    const html = '<div class="prize-row" style="display:flex;flex-wrap:wrap;gap:8px;margin-bottom:8px;align-items:center">'
        + '<select class="form-control" style="flex:1 1 110px" name="target_prizes[' + i + '][board]"><option value="sender">Pengirim</option><option value="receiver">Penerima</option><option value="both">Keduanya</option></select>'
        + '<input class="form-control" style="flex:1 1 120px" type="number" min="1" name="target_prizes[' + i + '][target_value]" placeholder="Target nilai">'
        + '<input class="form-control" style="flex:1 1 140px" name="target_prizes[' + i + '][prize_name]" placeholder="Nama hadiah target">'
        + '<input class="form-control" style="flex:1 1 90px" type="number" min="0" name="target_prizes[' + i + '][coins]" value="0" placeholder="Coins">'
        + '<select class="form-control" style="flex:2 1 220px" name="target_prizes[' + i + '][ware_id]">' + wareOptionsHtml() + '</select>'
        + '<input class="form-control" style="flex:1 1 100px" type="number" min="1" name="target_prizes[' + i + '][ware_days]" placeholder="Hari (opsional)">'
        + '<input class="form-control" style="flex:1 1 160px" name="target_prizes[' + i + '][description]" placeholder="Keterangan (opsional)">'
        + '<button type="button" class="pnl-btn pnl-btn--sm" onclick="this.parentNode.remove()">×</button></div>';
    document.getElementById('target-prizes').insertAdjacentHTML('beforeend', html);
}
</script>
