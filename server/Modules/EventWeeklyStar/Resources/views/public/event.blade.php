@php
$labels = [
    'id' => [
        'prizes' => 'Hadiah', 'rules' => 'Aturan', 'event_gifts' => 'Gift Event',
        'gift_note' => 'Kirim gift yang dipilih di atas untuk mengumpulkan nilai event.',
        'gift_empty' => 'Gift event belum diatur.', 'rank_prizes' => 'Hadiah Peringkat',
        'sender' => 'Pengirim', 'receiver' => 'Penerima', 'coins' => 'Coins',
        'days' => 'hari', 'prizes_empty' => 'Hadiah peringkat belum diatur.',
        'target_title' => 'Bonus Pencapaian', 'target' => 'Target', 'coin' => 'coin',
        'board_both' => 'Pengirim & Penerima', 'leaderboard' => 'Leaderboard',
        'my_sent' => 'Total Kirim (Anda)', 'my_received' => 'Total Terima (Anda)',
        'empty_sender' => 'Belum ada data pengirim.', 'empty_receiver' => 'Belum ada data penerima.',
        'rules_title' => 'Rules', 'rules_empty' => 'Aturan event belum diatur.',
        'upcoming' => 'Akan Datang', 'starts_in' => 'Mulai', 'live' => 'LIVE',
        'ends_in' => 'Sisa', 'ended' => 'Selesai', 'ago' => 'lalu',
        'h' => 'h', 'j' => 'j', 'm' => 'm', 'd' => 'd',
    ],
    'en' => [
        'prizes' => 'Prizes', 'rules' => 'Rules', 'event_gifts' => 'Event Gifts',
        'gift_note' => 'Send the selected gifts above to earn event points.',
        'gift_empty' => 'Event gifts are not set yet.', 'rank_prizes' => 'Rank Prizes',
        'sender' => 'Sender', 'receiver' => 'Receiver', 'coins' => 'Coins',
        'days' => 'days', 'prizes_empty' => 'Rank prizes are not set yet.',
        'target_title' => 'Achievement Bonus', 'target' => 'Target', 'coin' => 'coins',
        'board_both' => 'Sender & Receiver', 'leaderboard' => 'Leaderboard',
        'my_sent' => 'Your Sent Total', 'my_received' => 'Your Received Total',
        'empty_sender' => 'No sender data yet.', 'empty_receiver' => 'No receiver data yet.',
        'rules_title' => 'Rules', 'rules_empty' => 'Event rules are not set yet.',
        'upcoming' => 'Upcoming', 'starts_in' => 'Starts in', 'live' => 'LIVE',
        'ends_in' => 'Ends in', 'ended' => 'Ended', 'ago' => 'ago',
        'h' => 'd', 'j' => 'h', 'm' => 'm', 'd' => 's',
    ],
    'ar' => [
        'prizes' => 'الجوائز', 'rules' => 'الشروط', 'event_gifts' => 'هدايا الحدث',
        'gift_note' => 'أرسل الهدايا المختارة أعلاه لجمع نقاط الحدث.',
        'gift_empty' => 'لم يتم إعداد هدايا الحدث بعد.', 'rank_prizes' => 'جوائز الترتيب',
        'sender' => 'المرسل', 'receiver' => 'المستلم', 'coins' => 'عملة',
        'days' => 'يوم', 'prizes_empty' => 'لم يتم إعداد جوائز الترتيب بعد.',
        'target_title' => 'مكافأة الإنجاز', 'target' => 'الهدف', 'coin' => 'عملة',
        'board_both' => 'المرسل والمستلم', 'leaderboard' => 'لوحة الصدارة',
        'my_sent' => 'إجمالي الإرسال (أنت)', 'my_received' => 'إجمالي الاستلام (أنت)',
        'empty_sender' => 'لا توجد بيانات مرسلين بعد.', 'empty_receiver' => 'لا توجد بيانات مستلمين بعد.',
        'rules_title' => 'الشروط', 'rules_empty' => 'لم يتم إعداد شروط الحدث بعد.',
        'upcoming' => 'قادم', 'starts_in' => 'يبدأ خلال', 'live' => 'مباشر',
        'ends_in' => 'ينتهي خلال', 'ended' => 'انتهى', 'ago' => 'مضت',
        'h' => 'ي', 'j' => 'س', 'm' => 'د', 'd' => 'ث',
    ],
];
$t = $labels[$lang] ?? $labels['id'];
@endphp
<!DOCTYPE html>
<html lang="{{ $lang }}" dir="{{ $lang === 'ar' ? 'rtl' : 'ltr' }}">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no">
    <title>{{ $edition->title }}</title>
    <style>
        :root {
            color-scheme: dark;
            --gold: #f6d47a;
            --gold-deep: #c9922e;
            --red: #5b0b16;
            --red-2: #8e1725;
            --panel: rgba(70, 8, 17, .92);
            --line: rgba(246, 212, 122, .45);
            --muted: rgba(255, 244, 221, .7);
        }
        * { box-sizing: border-box; }
        html, body { margin: 0; padding: 0; }
        body {
            font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Arial, sans-serif;
            color: #fff8ea;
            min-height: 100vh;
            background:
                radial-gradient(120% 70% at 50% 0%, #b4252f 0%, #6e0d18 38%, #3b0610 72%, #1d0208 100%);
            -webkit-font-smoothing: antialiased;
        }
        .page { max-width: 760px; margin: 0 auto; padding: 0 12px 34px; }
        .hero-banner {
            position: relative;
            margin: 0 -12px 14px;
            overflow: hidden;
            background: #2a0409;
            box-shadow: 0 12px 34px rgba(0,0,0,.35);
        }
        .hero-banner img { display: block; width: 100%; max-height: 300px; object-fit: cover; }
        .hero-banner::after {
            content: "";
            position: absolute;
            inset: auto 0 0 0;
            height: 96px;
            background: linear-gradient(180deg, transparent, rgba(35, 3, 8, .88));
            pointer-events: none;
        }
        .hero-copy {
            position: absolute;
            left: 16px;
            right: 16px;
            bottom: 12px;
            z-index: 1;
            text-shadow: 0 2px 10px rgba(0,0,0,.7);
        }
        .hero-copy h1 { margin: 0; font-size: 25px; line-height: 1.1; letter-spacing: .2px; }
        .hero-copy .sub { margin-top: 3px; font-size: 13px; color: #ffe9bd; opacity: .95; }

        .top-tabs {
            display: grid;
            grid-template-columns: 1fr 1fr;
            gap: 12px;
            margin: 4px 0 12px;
        }
        .tab-btn {
            border: 1px solid var(--line);
            border-radius: 12px;
            padding: 12px 10px;
            font-size: 15px;
            font-weight: 800;
            letter-spacing: .3px;
            color: #ffe8b5;
            background: linear-gradient(180deg, #6f101c, #4a0711);
            box-shadow: inset 0 1px 0 rgba(255,255,255,.12), 0 5px 14px rgba(0,0,0,.25);
            cursor: pointer;
            display: flex;
            align-items: center;
            justify-content: center;
            gap: 8px;
        }
        .tab-btn.active {
            color: #4b1600;
            background: linear-gradient(180deg, #ffe9a6, #e7ad45);
            border-color: #fff1bf;
            box-shadow: 0 0 0 2px rgba(246,212,122,.18), 0 6px 18px rgba(0,0,0,.28);
        }
        .timer-wrap { display: flex; flex-direction: column; align-items: center; gap: 6px; margin-bottom: 12px; }
        .timer-pill {
            display: inline-flex;
            align-items: center;
            gap: 8px;
            padding: 7px 16px;
            border-radius: 999px;
            border: 1px solid rgba(255, 213, 120, .55);
            background: linear-gradient(180deg, rgba(164, 40, 27, .95), rgba(102, 14, 19, .95));
            box-shadow: inset 0 1px 0 rgba(255,255,255,.14), 0 4px 12px rgba(0,0,0,.2);
            font-size: 13px;
            font-weight: 700;
            color: #fff1c8;
        }
        .timer-pill .dot { width: 8px; height: 8px; border-radius: 50%; background: #ffd36a; box-shadow: 0 0 8px #ffd36a; }
        .period { font-size: 11px; color: var(--muted); text-align: center; }

        .panel {
            position: relative;
            border: 1px solid var(--line);
            border-radius: 16px;
            background:
                linear-gradient(180deg, rgba(113, 17, 28, .92), rgba(57, 6, 13, .95));
            box-shadow: inset 0 1px 0 rgba(255,255,255,.08), 0 10px 26px rgba(0,0,0,.24);
            padding: 14px 12px 16px;
            margin-bottom: 14px;
        }
        .panel::before {
            content: "";
            position: absolute;
            inset: 4px;
            border: 1px solid rgba(246, 212, 122, .14);
            border-radius: 12px;
            pointer-events: none;
        }
        .section-title {
            position: relative;
            text-align: center;
            margin: 0 0 12px;
            font-size: 15px;
            font-weight: 800;
            letter-spacing: .4px;
            color: #ffe9b5;
            text-transform: uppercase;
        }
        .section-title::before, .section-title::after {
            content: "";
            position: absolute;
            top: 50%;
            width: 28%;
            height: 1px;
            background: linear-gradient(90deg, transparent, rgba(246,212,122,.6));
        }
        .section-title::before { left: 0; }
        .section-title::after { right: 0; transform: scaleX(-1); }

        .gift-grid {
            display: flex;
            flex-wrap: wrap;
            justify-content: center;
            gap: 10px;
        }
        .gift-item { width: 74px; text-align: center; }
        .gift-thumb {
            width: 66px;
            height: 66px;
            margin: 0 auto;
            padding: 3px;
            border-radius: 12px;
            background: linear-gradient(145deg, #ffecad, #b97b1f);
            box-shadow: 0 4px 10px rgba(0,0,0,.3);
        }
        .gift-thumb img {
            width: 100%;
            height: 100%;
            object-fit: cover;
            border-radius: 9px;
            background: #3a0810;
            display: block;
        }
        .gift-thumb .fallback {
            width: 100%; height: 100%; border-radius: 9px; display: grid; place-items: center;
            background: #3a0810; font-size: 28px;
        }
        .gift-name {
            margin-top: 5px;
            font-size: 10px;
            line-height: 1.2;
            color: #ffe9c4;
            display: -webkit-box;
            -webkit-line-clamp: 2;
            -webkit-box-orient: vertical;
            overflow: hidden;
        }
        .gift-price { font-size: 9px; color: var(--muted); margin-top: 2px; }
        .gift-note { margin-top: 10px; text-align: center; font-size: 11px; color: var(--muted); }

        .board-block { margin-top: 12px; }
        .board-block:first-of-type { margin-top: 0; }
        .board-label {
            display: inline-flex;
            align-items: center;
            padding: 4px 10px;
            border-radius: 999px;
            background: rgba(255, 217, 128, .13);
            border: 1px solid rgba(255, 217, 128, .32);
            color: #ffe6a9;
            font-size: 11px;
            font-weight: 700;
            margin-bottom: 8px;
        }
        .prize-rank-grid { display: grid; gap: 10px; }
        .rank-card {
            border: 1px solid rgba(246, 212, 122, .32);
            border-radius: 13px;
            background: rgba(42, 4, 10, .42);
            padding: 10px;
        }
        .rank-head {
            text-align: center;
            font-size: 13px;
            font-weight: 800;
            letter-spacing: .7px;
            color: #ffd978;
            margin-bottom: 9px;
            text-shadow: 0 1px 4px rgba(0,0,0,.5);
        }
        .prize-items {
            display: grid;
            grid-template-columns: repeat(3, minmax(0, 1fr));
            gap: 8px;
        }
        .prize-tile {
            border: 1px solid rgba(255, 222, 151, .24);
            border-radius: 11px;
            background: linear-gradient(180deg, rgba(120, 22, 31, .62), rgba(55, 6, 12, .72));
            padding: 8px 5px 7px;
            text-align: center;
            min-height: 112px;
            display: flex;
            flex-direction: column;
            align-items: center;
            justify-content: flex-start;
            gap: 4px;
        }
        .prize-tile .tile-img {
            width: 54px;
            height: 54px;
            border-radius: 11px;
            object-fit: cover;
            background: rgba(0,0,0,.22);
            border: 1px solid rgba(255, 224, 156, .35);
            display: block;
        }
        .prize-tile .tile-fallback {
            width: 54px; height: 54px; border-radius: 11px; display: grid; place-items: center;
            font-size: 27px; background: rgba(0,0,0,.22); border: 1px solid rgba(255, 224, 156, .35);
        }
        .coin-orb {
            width: 52px; height: 52px; border-radius: 50%;
            display: grid; place-items: center;
            font-size: 24px; font-weight: 900; color: #6a3900;
            background: radial-gradient(circle at 32% 28%, #fff5c2 0%, #ffd55e 42%, #d7921e 100%);
            border: 2px solid #fff0a8;
            box-shadow: 0 3px 10px rgba(0,0,0,.35), inset 0 -2px 4px rgba(130,70,0,.35);
        }
        .tile-value { font-size: 11px; font-weight: 800; color: #fff0c9; line-height: 1.15; word-break: break-word; }
        .tile-label { font-size: 9px; color: var(--muted); line-height: 1.2; }
        .rank-note { margin-top: 7px; font-size: 10px; color: var(--muted); text-align: center; }

        .target-card {
            display: flex; align-items: center; gap: 10px;
            border: 1px solid rgba(246,212,122,.3);
            border-radius: 12px;
            background: rgba(42,4,10,.4);
            padding: 9px 10px;
            margin-bottom: 8px;
        }
        .target-icon { width: 44px; height: 44px; border-radius: 10px; overflow: hidden; flex: 0 0 auto; border: 1px solid rgba(255,224,156,.35); background: rgba(0,0,0,.2); display: grid; place-items: center; font-size: 22px; }
        .target-icon img { width: 100%; height: 100%; object-fit: cover; }
        .target-main { flex: 1; min-width: 0; }
        .target-title { font-size: 12px; font-weight: 800; color: #ffe6a9; }
        .target-sub { font-size: 10px; color: var(--muted); margin-top: 2px; }
        .target-coins { font-size: 11px; font-weight: 800; color: #ffe28a; white-space: nowrap; }

        .lb-tabs { display: flex; gap: 8px; margin-bottom: 10px; }
        .lb-tab {
            flex: 1; border: 1px solid rgba(255, 221, 150, .28);
            background: rgba(255,255,255,.05); color: #ffe9c4;
            border-radius: 10px; padding: 8px 6px; font-size: 12px; font-weight: 700; cursor: pointer;
        }
        .lb-tab.active { background: linear-gradient(180deg, #ffe5a0, #dca33c); color: #4c1700; border-color: #fff0c0; }
        .lb-row { display: flex; align-items: center; gap: 9px; padding: 8px 4px; border-bottom: 1px solid rgba(255, 225, 160, .11); }
        .lb-row:last-child { border-bottom: 0; }
        .lb-rank {
            width: 30px; height: 30px; border-radius: 50%;
            display: grid; place-items: center; flex: 0 0 auto;
            font-size: 11px; font-weight: 800;
            background: rgba(255,255,255,.09); color: #ffe9c4;
            border: 1px solid rgba(255,225,160,.18);
        }
        .lb-rank.top1 { background: linear-gradient(180deg, #ffe996, #d89c28); color: #4d1600; border-color: #fff1b8; }
        .lb-rank.top2 { background: linear-gradient(180deg, #eef2f7, #aeb8c5); color: #26303d; border-color: #fff; }
        .lb-rank.top3 { background: linear-gradient(180deg, #e5aa72, #a96328); color: #331400; border-color: #ffd2a1; }
        .lb-avatar {
            width: 32px; height: 32px; border-radius: 50%; flex: 0 0 auto;
            display: grid; place-items: center; overflow: hidden;
            font-size: 12px; font-weight: 800; color: #fff4d5;
            background: linear-gradient(135deg, #a92b37, #4e0a14);
            border: 1px solid rgba(255, 225, 160, .35);
        }
        .lb-avatar img { width: 100%; height: 100%; object-fit: cover; display: block; }
        .lb-avatar .lb-initial { display: grid; place-items: center; width: 100%; height: 100%; }
        .lb-main { flex: 1; min-width: 0; }
        .lb-name { font-size: 12px; font-weight: 700; color: #fff4dd; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
        .lb-uid { font-size: 9px; color: var(--muted); margin-top: 1px; }
        .lb-total { font-size: 12px; font-weight: 800; color: #ffe08b; white-space: nowrap; }
        .empty { text-align: center; color: var(--muted); font-size: 12px; padding: 16px 0; }

        .rules {
            white-space: pre-wrap;
            font-size: 13px;
            line-height: 1.65;
            color: #fff3dd;
            padding: 2px 3px 4px;
        }
        .my-stats { display: grid; grid-template-columns: 1fr 1fr; gap: 8px; margin-bottom: 12px; }
        .my-stat {
            border: 1px solid rgba(255, 224, 156, .25);
            border-radius: 11px;
            background: rgba(42, 4, 10, .42);
            padding: 8px 10px;
        }
        .my-stat .label { font-size: 10px; color: var(--muted); }
        .my-stat .value { margin-top: 2px; font-size: 14px; font-weight: 800; color: #ffe28a; }
        .hidden { display: none !important; }
    </style>
</head>
<body>
<div class="page">
    @if ($edition->banner_url)
        <div class="hero-banner">
            <img src="{{ str_starts_with($edition->banner_url, 'http') ? $edition->banner_url : asset($edition->banner_url) }}" alt="{{ $edition->title }}">
            <div class="hero-copy">
                <h1>{{ $edition->title }}</h1>
                @if ($edition->subtitle)
                    <div class="sub">{{ $edition->subtitle }}</div>
                @endif
            </div>
        </div>
    @else
        <div class="panel" style="margin-top:12px">
            <h1 style="margin:0;text-align:center">{{ $edition->title }}</h1>
            @if ($edition->subtitle)<div class="period" style="margin-top:4px">{{ $edition->subtitle }}</div>@endif
        </div>
    @endif

    <div class="top-tabs">
        <button type="button" class="tab-btn active" data-tab="prizes">🏆 {{ $t['prizes'] }}</button>
        <button type="button" class="tab-btn" data-tab="rules">📜 {{ $t['rules'] }}</button>
    </div>

    <div class="timer-wrap">
        <div class="timer-pill">
            <span class="dot"></span>
            <span id="state-chip">—</span>
            <span id="countdown-chip">—</span>
        </div>
        <div class="period">
            {{ $edition->start_at ? $edition->start_at->copy()->setTimezone('Asia/Jakarta')->format('d/m/Y H:i') : '-' }}
            — {{ $edition->end_at ? $edition->end_at->copy()->setTimezone('Asia/Jakarta')->format('d/m/Y H:i') : '-' }} WIB
        </div>
    </div>

    @if ($viewer)
        <div class="my-stats">
            <div class="my-stat">
                <div class="label">{{ $t['my_sent'] }}</div>
                <div class="value">{{ number_format((float) $mySender, 0, ',', '.') }}</div>
            </div>
            <div class="my-stat">
                <div class="label">{{ $t['my_received'] }}</div>
                <div class="value">{{ number_format((float) $myReceiver, 0, ',', '.') }}</div>
            </div>
        </div>
    @endif

    <section id="tab-prizes">
        <div class="panel">
            <div class="section-title">{{ $t['event_gifts'] }}</div>
            @if (count($gifts) > 0)
                <div class="gift-grid">
                    @foreach ($gifts as $gift)
                        <div class="gift-item">
                            <div class="gift-thumb">
                                @if ($gift['image'])
                                    <img src="{{ $gift['image'] }}" alt="{{ $gift['name'] }}" loading="lazy">
                                @else
                                    <div class="fallback">🎁</div>
                                @endif
                            </div>
                            <div class="gift-name">{{ $gift['name'] }}</div>
                            <div class="gift-price">{{ number_format((int) $gift['price'], 0, ',', '.') }}</div>
                        </div>
                    @endforeach
                </div>
                <div class="gift-note">{{ $t['gift_note'] }}</div>
            @else
                <div class="empty">{{ $t['gift_empty'] }}</div>
            @endif
        </div>

        <div class="panel">
            <div class="section-title">{{ $t['rank_prizes'] }}</div>
            @php $hasPrizes = false; @endphp
            @foreach (['sender' => $t['sender'], 'receiver' => $t['receiver']] as $board => $boardLabel)
                @if (!empty($prizeGroups[$board]))
                    @php $hasPrizes = true; @endphp
                    <div class="board-block">
                        <div class="board-label">{{ $boardLabel }}</div>
                        <div class="prize-rank-grid">
                            @foreach ($prizeGroups[$board] as $group)
                                <div class="rank-card">
                                    <div class="rank-head">{{ $group['label'] }}</div>
                                    <div class="prize-items">
                                        @if ($group['coins'] > 0)
                                            <div class="prize-tile">
                                                <div class="coin-orb">C</div>
                                                <div class="tile-value">{{ number_format((int) $group['coins'], 0, ',', '.') }}</div>
                                                <div class="tile-label">{{ $t['coins'] }}</div>
                                            </div>
                                        @endif
                                        @foreach ($group['items'] as $item)
                                            <div class="prize-tile">
                                                @if (!empty($item['image']))
                                                    <img class="tile-img" src="{{ $item['image'] }}" alt="{{ $item['name'] }}" loading="lazy">
                                                @else
                                                    <div class="tile-fallback">{{ $item['type_icon'] }}</div>
                                                @endif
                                                <div class="tile-value">{{ $item['name'] }}</div>
                                                <div class="tile-label">{{ $item['type_label'] }}@if ((int) $item['days'] > 0) · {{ (int) $item['days'] }} {{ $t['days'] }} @endif</div>
                                            </div>
                                        @endforeach
                                    </div>
                                    @if (!empty($group['notes']))
                                        <div class="rank-note">{{ implode(' • ', array_unique($group['notes'])) }}</div>
                                    @endif
                                </div>
                            @endforeach
                        </div>
                    </div>
                @endif
            @endforeach
            @if (!$hasPrizes)
                <div class="empty">{{ $t['prizes_empty'] }}</div>
            @endif
        </div>

        @if (count($targets) > 0)
            <div class="panel">
                <div class="section-title">{{ $t['target_title'] }}</div>
                @foreach ($targets as $target)
                    <div class="target-card">
                        <div class="target-icon">
                            @if (!empty($target['item']['image']))
                                <img src="{{ $target['item']['image'] }}" alt="{{ $target['item']['name'] }}" loading="lazy">
                            @else
                                {{ $target['item']['type_icon'] ?? '🎁' }}
                            @endif
                        </div>
                        <div class="target-main">
                            <div class="target-title">{{ $target['name'] }}</div>
                            <div class="target-sub">{{ $target['board'] === 'receiver' ? $t['receiver'] : ($target['board'] === 'both' ? $t['board_both'] : $t['sender']) }} · {{ $t['target'] }} {{ number_format((int) $target['target_value'], 0, ',', '.') }}</div>
                            @if ($target['item'])
                                <div class="target-sub">{{ $target['item']['type_label'] }}@if ((int) $target['item']['days'] > 0) · {{ (int) $target['item']['days'] }} {{ $t['days'] }} @endif</div>
                            @endif
                            @if ($target['description'] !== '')
                                <div class="target-sub">{{ $target['description'] }}</div>
                            @endif
                        </div>
                        @if ($target['coins'] > 0)
                            <div class="target-coins">{{ number_format((int) $target['coins'], 0, ',', '.') }} {{ $t['coin'] }}</div>
                        @endif
                    </div>
                @endforeach
            </div>
        @endif

        <div class="panel">
            <div class="section-title">{{ $t['leaderboard'] }}</div>
            <div class="lb-tabs">
                <button type="button" class="lb-tab active" data-board="sender">{{ $t['sender'] }}</button>
                <button type="button" class="lb-tab" data-board="receiver">{{ $t['receiver'] }}</button>
                <button type="button" class="lb-tab" data-board="rules">{{ $t['rules'] }}</button>
            </div>
            <div id="board-sender">
                @forelse ($sender as $i => $row)
                    <div class="lb-row">
                        <div class="lb-rank {{ $i === 0 ? 'top1' : ($i === 1 ? 'top2' : ($i === 2 ? 'top3' : '')) }}">{{ $i + 1 }}</div>
                        <div class="lb-avatar">
                            @if (!empty($row['avatar']))
                                <img src="{{ $row['avatar'] }}" alt="{{ $row['name'] }}" loading="lazy" onerror="this.style.display='none';this.nextElementSibling.style.display='grid';">
                                <span class="lb-initial" style="display:none">{{ mb_strtoupper(mb_substr((string) $row['name'], 0, 1)) }}</span>
                            @else
                                <span class="lb-initial">{{ mb_strtoupper(mb_substr((string) $row['name'], 0, 1)) }}</span>
                            @endif
                        </div>
                        <div class="lb-main">
                            <div class="lb-name">{{ $row['name'] }}</div>
                            @if (!empty($row['uid']))<div class="lb-uid">UID {{ $row['uid'] }}</div>@endif
                        </div>
                        <div class="lb-total">{{ number_format($row['total'], 0, ',', '.') }}</div>
                    </div>
                @empty
                    <div class="empty">{{ $t['empty_sender'] }}</div>
                @endforelse
            </div>
            <div id="board-receiver" class="hidden">
                @forelse ($receiver as $i => $row)
                    <div class="lb-row">
                        <div class="lb-rank {{ $i === 0 ? 'top1' : ($i === 1 ? 'top2' : ($i === 2 ? 'top3' : '')) }}">{{ $i + 1 }}</div>
                        <div class="lb-avatar">
                            @if (!empty($row['avatar']))
                                <img src="{{ $row['avatar'] }}" alt="{{ $row['name'] }}" loading="lazy" onerror="this.style.display='none';this.nextElementSibling.style.display='grid';">
                                <span class="lb-initial" style="display:none">{{ mb_strtoupper(mb_substr((string) $row['name'], 0, 1)) }}</span>
                            @else
                                <span class="lb-initial">{{ mb_strtoupper(mb_substr((string) $row['name'], 0, 1)) }}</span>
                            @endif
                        </div>
                        <div class="lb-main">
                            <div class="lb-name">{{ $row['name'] }}</div>
                            @if (!empty($row['uid']))<div class="lb-uid">UID {{ $row['uid'] }}</div>@endif
                        </div>
                        <div class="lb-total">{{ number_format($row['total'], 0, ',', '.') }}</div>
                    </div>
                @empty
                    <div class="empty">{{ $t['empty_receiver'] }}</div>
                @endforelse
            </div>
            <div id="board-rules" class="hidden">
                <div class="rules">{{ $rules ?: $t['rules_empty'] }}</div>
            </div>
        </div>
    </section>

    <section id="tab-rules" class="hidden">
        <div class="panel">
            <div class="section-title">{{ $t['rules_title'] }}</div>
            <div class="rules">{{ $rules ?: $t['rules_empty'] }}</div>
        </div>
    </section>
</div>

<script>
(function () {
    const start = new Date('{{ optional($edition->start_at)->toIso8601String() }}').getTime();
    const end = new Date('{{ optional($edition->end_at)->toIso8601String() }}').getTime();
    const stateChip = document.getElementById('state-chip');
    const countdownChip = document.getElementById('countdown-chip');

    const T = @json($t);
    function fmt(ms) {
        if (ms < 0) ms = 0;
        const s = Math.floor(ms / 1000);
        const d = Math.floor(s / 86400);
        const h = Math.floor((s % 86400) / 3600);
        const m = Math.floor((s % 3600) / 60);
        const sec = s % 60;
        return (d > 0 ? d + T.h + ' ' : '') + h + T.j + ' ' + m + T.m + ' ' + sec + T.d;
    }
    function tick() {
        const now = Date.now();
        if (now < start) {
            stateChip.textContent = T.upcoming;
            countdownChip.textContent = T.starts_in + ' ' + fmt(start - now);
        } else if (now < end) {
            stateChip.textContent = T.live;
            countdownChip.textContent = T.ends_in + ' ' + fmt(end - now);
        } else {
            stateChip.textContent = T.ended;
            countdownChip.textContent = fmt(now - end) + ' ' + T.ago;
        }
    }
    tick();
    setInterval(tick, 1000);

    document.querySelectorAll('.tab-btn').forEach(function (btn) {
        btn.addEventListener('click', function () {
            document.querySelectorAll('.tab-btn').forEach(function (b) { b.classList.remove('active'); });
            btn.classList.add('active');
            const tab = btn.getAttribute('data-tab');
            document.getElementById('tab-prizes').classList.toggle('hidden', tab !== 'prizes');
            document.getElementById('tab-rules').classList.toggle('hidden', tab !== 'rules');
        });
    });

    document.querySelectorAll('.lb-tab').forEach(function (btn) {
        btn.addEventListener('click', function () {
            document.querySelectorAll('.lb-tab').forEach(function (b) { b.classList.remove('active'); });
            btn.classList.add('active');
            const board = btn.getAttribute('data-board');
            document.getElementById('board-sender').classList.toggle('hidden', board !== 'sender');
            document.getElementById('board-receiver').classList.toggle('hidden', board !== 'receiver');
            document.getElementById('board-rules').classList.toggle('hidden', board !== 'rules');
        });
    });
})();
</script>
</body>
</html>
