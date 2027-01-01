<!DOCTYPE html>
<html lang="{{ $lang }}">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1">
    <title>{{ $edition->title }}</title>
    <style>
        :root { color-scheme: dark; }
        * { box-sizing: border-box; }
        body {
            margin: 0;
            padding: 0;
            font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Arial, sans-serif;
            background: linear-gradient(180deg, #1a1033 0%, #0b1020 45%, #0b1020 100%);
            color: #f7f7fb;
            min-height: 100vh;
        }
        .wrap { max-width: 760px; margin: 0 auto; padding: 16px 14px 40px; }
        .banner { width: 100%; max-height: 220px; object-fit: cover; border-radius: 16px; display: block; margin-bottom: 14px; background: #22183f; }
        .hero { background: rgba(255,255,255,.06); border: 1px solid rgba(255,255,255,.1); border-radius: 16px; padding: 16px; margin-bottom: 14px; }
        .hero h1 { margin: 0 0 6px; font-size: 22px; line-height: 1.2; }
        .hero .sub { opacity: .78; font-size: 14px; margin-bottom: 12px; }
        .chips { display: flex; flex-wrap: wrap; gap: 8px; }
        .chip { display: inline-flex; align-items: center; padding: 5px 10px; border-radius: 999px; font-size: 12px; background: rgba(139,92,246,.22); color: #ddd6fe; border: 1px solid rgba(139,92,246,.35); }
        .chip.live { background: rgba(34,197,94,.2); color: #bbf7d0; border-color: rgba(34,197,94,.35); }
        .chip.ended { background: rgba(148,163,184,.18); color: #cbd5e1; border-color: rgba(148,163,184,.3); }
        .card { background: rgba(255,255,255,.055); border: 1px solid rgba(255,255,255,.1); border-radius: 16px; padding: 14px; margin-bottom: 14px; }
        .card h2 { margin: 0 0 10px; font-size: 16px; color: #f5d0fe; }
        .rules { white-space: pre-wrap; line-height: 1.55; font-size: 14px; opacity: .9; }
        .prize-group { margin-bottom: 12px; }
        .prize-group:last-child { margin-bottom: 0; }
        .prize-title { font-size: 12px; text-transform: uppercase; letter-spacing: .06em; opacity: .65; margin-bottom: 6px; }
        .prize-row { display: flex; align-items: center; justify-content: space-between; gap: 10px; padding: 9px 10px; background: rgba(255,255,255,.045); border-radius: 10px; margin-bottom: 6px; }
        .prize-row .rank { min-width: 54px; font-weight: 700; color: #facc15; font-size: 13px; }
        .prize-row .name { flex: 1; font-size: 14px; }
        .prize-row .coins { font-size: 13px; color: #86efac; font-weight: 600; white-space: nowrap; }
        .prize-row .desc { font-size: 11px; opacity: .65; margin-top: 2px; }
        .board-tabs { display: flex; gap: 8px; margin-bottom: 10px; }
        .board-tab { flex: 1; text-align: center; padding: 8px 10px; border-radius: 10px; border: 1px solid rgba(255,255,255,.14); background: rgba(255,255,255,.04); color: #e2e8f0; font-size: 13px; cursor: pointer; }
        .board-tab.active { background: rgba(139,92,246,.35); border-color: rgba(139,92,246,.65); color: #fff; }
        .lb-row { display: flex; align-items: center; gap: 10px; padding: 9px 6px; border-bottom: 1px solid rgba(255,255,255,.06); }
        .lb-row:last-child { border-bottom: 0; }
        .lb-rank { width: 28px; height: 28px; border-radius: 50%; display: grid; place-items: center; font-size: 12px; font-weight: 700; background: rgba(255,255,255,.08); color: #e2e8f0; flex: 0 0 auto; }
        .lb-rank.top1 { background: #facc15; color: #422006; }
        .lb-rank.top2 { background: #cbd5e1; color: #1e293b; }
        .lb-rank.top3 { background: #d97706; color: #fff7ed; }
        .lb-name { flex: 1; font-size: 14px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
        .lb-total { font-size: 13px; color: #fde68a; font-weight: 600; }
        .empty { font-size: 13px; opacity: .65; text-align: center; padding: 16px 0; }
        .my-box { display: flex; gap: 10px; flex-wrap: wrap; margin-top: 10px; }
        .my-item { flex: 1; min-width: 140px; background: rgba(255,255,255,.05); border-radius: 10px; padding: 10px; }
        .my-item .label { font-size: 11px; opacity: .65; }
        .my-item .val { font-size: 16px; font-weight: 700; color: #fde68a; margin-top: 2px; }
    </style>
</head>
<body>
<div class="wrap">
    @if ($edition->banner_url)
        <img class="banner" src="{{ str_starts_with($edition->banner_url, 'http') ? $edition->banner_url : asset($edition->banner_url) }}" alt="{{ $edition->title }}">
    @endif

    <div class="hero">
        <h1>{{ $edition->title }}</h1>
        @if ($edition->subtitle)
            <div class="sub">{{ $edition->subtitle }}</div>
        @endif
        <div class="chips">
            <span id="state-chip" class="chip">—</span>
            <span id="countdown-chip" class="chip">—</span>
            <span class="chip">{{ $edition->start_at ? $edition->start_at->copy()->setTimezone('Asia/Jakarta')->format('d/m/Y H:i') : '-' }} — {{ $edition->end_at ? $edition->end_at->copy()->setTimezone('Asia/Jakarta')->format('d/m/Y H:i') : '-' }} WIB</span>
        </div>
        @if ($viewer)
            <div class="my-box">
                <div class="my-item">
                    <div class="label">Total Kirim (Anda)</div>
                    <div class="val">{{ number_format((float) $mySender, 0, ',', '.') }}</div>
                </div>
                <div class="my-item">
                    <div class="label">Total Terima (Anda)</div>
                    <div class="val">{{ number_format((float) $myReceiver, 0, ',', '.') }}</div>
                </div>
            </div>
        @endif
    </div>

    <div class="card">
        <h2>Aturan Event</h2>
        <div class="rules">{{ $rules ?: 'Aturan event belum diatur.' }}</div>
    </div>

    @if ($edition->rankPrizes->isNotEmpty())
        <div class="card">
            <h2>Hadiah Peringkat</h2>
            @foreach (['sender' => 'Pengirim Terbanyak', 'receiver' => 'Penerima Terbanyak'] as $board => $boardLabel)
                @php $rows = $edition->rankPrizes->whereIn('board', [$board, 'both']); @endphp
                @if ($rows->isNotEmpty())
                    <div class="prize-group">
                        <div class="prize-title">{{ $boardLabel }}</div>
                        @foreach ($rows as $prize)
                            <div class="prize-row">
                                <div class="rank">
                                    @if ((int) $prize->rank_from === (int) $prize->rank_to)
                                        TOP {{ $prize->rank_from }}
                                    @else
                                        TOP {{ $prize->rank_from }}-{{ $prize->rank_to }}
                                    @endif
                                </div>
                                <div class="name">
                                    {{ $prize->prize_name }}
                                    @if ($prize->ware_id)
                                        <div class="desc">Hadiah Store</div>
                                    @endif
                                    @if ($prize->description)
                                        <div class="desc">{{ $prize->description }}</div>
                                    @endif
                                </div>
                                @if ((int) $prize->coins > 0)
                                    <div class="coins">{{ number_format((int) $prize->coins, 0, ',', '.') }} coins</div>
                                @endif
                            </div>
                        @endforeach
                    </div>
                @endif
            @endforeach
        </div>
    @endif

    @if ($edition->targetPrizes->isNotEmpty())
        <div class="card">
            <h2>Target Pencapaian</h2>
            @foreach ($edition->targetPrizes as $prize)
                <div class="prize-row">
                    <div class="rank" style="min-width:64px">
                        {{ $prize->board === 'receiver' ? 'TERIMA' : ($prize->board === 'both' ? 'KIRIM/TERIMA' : 'KIRIM') }}
                    </div>
                    <div class="name">
                        Target {{ number_format((int) $prize->target_value, 0, ',', '.') }} — {{ $prize->prize_name }}
                        @if ($prize->ware_id)
                            <div class="desc">Hadiah Store</div>
                        @endif
                        @if ($prize->description)
                            <div class="desc">{{ $prize->description }}</div>
                        @endif
                    </div>
                    @if ((int) $prize->coins > 0)
                        <div class="coins">{{ number_format((int) $prize->coins, 0, ',', '.') }} coins</div>
                    @endif
                </div>
            @endforeach
        </div>
    @endif

    <div class="card">
        <h2>Leaderboard</h2>
        <div class="board-tabs">
            <button type="button" class="board-tab active" data-board="sender">Pengirim</button>
            <button type="button" class="board-tab" data-board="receiver">Penerima</button>
        </div>
        <div id="board-sender">
            @forelse ($sender as $i => $row)
                <div class="lb-row">
                    <div class="lb-rank {{ $i === 0 ? 'top1' : ($i === 1 ? 'top2' : ($i === 2 ? 'top3' : '')) }}">{{ $i + 1 }}</div>
                    <div class="lb-name">{{ $row['name'] }} @if($row['uid']) <span style="opacity:.5;font-size:11px">UID {{ $row['uid'] }}</span> @endif</div>
                    <div class="lb-total">{{ number_format($row['total'], 0, ',', '.') }}</div>
                </div>
            @empty
                <div class="empty">Belum ada data pengirim.</div>
            @endforelse
        </div>
        <div id="board-receiver" style="display:none">
            @forelse ($receiver as $i => $row)
                <div class="lb-row">
                    <div class="lb-rank {{ $i === 0 ? 'top1' : ($i === 1 ? 'top2' : ($i === 2 ? 'top3' : '')) }}">{{ $i + 1 }}</div>
                    <div class="lb-name">{{ $row['name'] }} @if($row['uid']) <span style="opacity:.5;font-size:11px">UID {{ $row['uid'] }}</span> @endif</div>
                    <div class="lb-total">{{ number_format($row['total'], 0, ',', '.') }}</div>
                </div>
            @empty
                <div class="empty">Belum ada data penerima.</div>
            @endforelse
        </div>
    </div>
</div>

<script>
(function () {
    const start = new Date('{{ optional($edition->start_at)->toIso8601String() }}').getTime();
    const end = new Date('{{ optional($edition->end_at)->toIso8601String() }}').getTime();
    const stateChip = document.getElementById('state-chip');
    const countdownChip = document.getElementById('countdown-chip');
    function fmt(ms) {
        if (ms < 0) ms = 0;
        const s = Math.floor(ms / 1000);
        const d = Math.floor(s / 86400);
        const h = Math.floor((s % 86400) / 3600);
        const m = Math.floor((s % 3600) / 60);
        const sec = s % 60;
        return (d > 0 ? d + 'h ' : '') + h + 'j ' + m + 'm ' + sec + 'd';
    }
    function tick() {
        const now = Date.now();
        if (now < start) {
            stateChip.textContent = 'Akan Datang';
            stateChip.className = 'chip';
            countdownChip.textContent = 'Mulai ' + fmt(start - now);
        } else if (now < end) {
            stateChip.textContent = 'LIVE';
            stateChip.className = 'chip live';
            countdownChip.textContent = 'Selesai ' + fmt(end - now);
        } else {
            stateChip.textContent = 'Selesai';
            stateChip.className = 'chip ended';
            countdownChip.textContent = 'Berakhir ' + fmt(now - end) + ' lalu';
        }
    }
    tick();
    setInterval(tick, 1000);

    document.querySelectorAll('.board-tab').forEach(function (btn) {
        btn.addEventListener('click', function () {
            document.querySelectorAll('.board-tab').forEach(function (b) { b.classList.remove('active'); });
            btn.classList.add('active');
            const board = btn.getAttribute('data-board');
            document.getElementById('board-sender').style.display = board === 'sender' ? '' : 'none';
            document.getElementById('board-receiver').style.display = board === 'receiver' ? '' : 'none';
        });
    });
})();
</script>
</body>
</html>
