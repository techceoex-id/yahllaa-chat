<?php

declare(strict_types=1);

namespace Modules\EventWeeklyStar\Http\Controllers;

use App\Http\Controllers\Controller;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Laravel\Sanctum\PersonalAccessToken;
use Modules\EventWeeklyStar\Entities\WeeklyStarEdition;
use Modules\EventWeeklyStar\Services\WeeklyStarService;

class WeeklyStarPageController extends Controller
{
    public function show(Request $request, WeeklyStarService $service)
    {
        $edition = $request->filled('edition')
            ? WeeklyStarEdition::query()->find((int) $request->query('edition'))
            : $service->featuredEdition();

        if (! $edition) {
            abort(404);
        }

        $lang = (string) $request->query('lang', 'id');
        if (! in_array($lang, ['id', 'en', 'ar'], true)) {
            $lang = 'id';
        }
        $rules = $edition->{'rules_' . $lang} ?: ($edition->rules_id ?: $edition->rules_en);

        $sender = $service->rankings($edition, 'sender', 100);
        $receiver = $service->rankings($edition, 'receiver', 100);

        $mySender = null;
        $myReceiver = null;
        $viewer = null;
        $token = (string) $request->query('token', '');
        if ($token !== '') {
            try {
                $pat = PersonalAccessToken::findToken($token);
                $viewer = $pat?->tokenable;
                if ($viewer) {
                    $mySender = $service->userTotal($edition, 'sender', (int) $viewer->id);
                    $myReceiver = $service->userTotal($edition, 'receiver', (int) $viewer->id);
                }
            } catch (\Throwable) {
                $viewer = null;
            }
        }

        $gifts = $this->eventGifts($edition);
        $wares = $this->eventWares($edition);
        $prizeGroups = $this->prizeGroups($edition, $wares);
        $targets = $this->targetPrizes($edition, $wares);

        return view('event_weekly_star::public.event', [
            'edition' => $edition,
            'rules' => $rules,
            'sender' => $sender,
            'receiver' => $receiver,
            'viewer' => $viewer,
            'mySender' => $mySender,
            'myReceiver' => $myReceiver,
            'lang' => $lang,
            'gifts' => $gifts,
            'prizeGroups' => $prizeGroups,
            'targets' => $targets,
        ]);
    }

    private function eventGifts(WeeklyStarEdition $edition): array
    {
        $ids = array_values(array_filter(array_map('intval', $edition->gift_ids ?? [])));
        $query = DB::table('gifts');
        if ($ids !== []) {
            $query->whereIn('id', $ids);
        } else {
            $query->where('enable', 1);
        }

        return $query->orderBy('sort')->orderBy('id')->limit(30)->get()
            ->map(function ($gift): array {
                $raw = $this->stillImage($gift->img ?? null, $gift->show_img ?? null);
                $name = trim((string) ($gift->name ?? $gift->e_name ?? ('Gift #' . $gift->id)));

                return [
                    'id' => (int) $gift->id,
                    'name' => $name,
                    'price' => (int) ($gift->price ?? 0),
                    'image' => $raw !== '' ? (string) getImagePath($raw) : '',
                ];
            })->all();
    }

    private function eventWares(WeeklyStarEdition $edition): array
    {
        $ids = $edition->rankPrizes->pluck('ware_id')
            ->merge($edition->targetPrizes->pluck('ware_id'))
            ->filter()
            ->map(fn ($id) => (int) $id)
            ->unique()
            ->values()
            ->all();

        if ($ids === []) {
            return [];
        }

        $rows = DB::table('wares')->whereIn('id', $ids)->get();
        $out = [];
        foreach ($rows as $ware) {
            $raw = $this->stillImage($ware->show_img ?? null, $ware->img1 ?? null, $ware->img2 ?? null);
            $type = (int) ($ware->type ?? 0);
            $out[(int) $ware->id] = [
                'id' => (int) $ware->id,
                'name' => trim((string) ($ware->name ?? ('Store item #' . $ware->id))),
                'type' => $type,
                'type_label' => match ($type) {
                    4, 28 => 'Frame',
                    5 => 'Bubble',
                    6 => 'Entrance',
                    8 => 'Badge',
                    7 => 'Mic Slot',
                    default => 'Item',
                },
                'type_icon' => match ($type) {
                    4, 28 => '🖼️',
                    5 => '💬',
                    6 => '🚪',
                    8 => '🎖️',
                    default => '🎁',
                },
                'image' => $raw !== '' ? (string) getImagePath($raw) : '',
                'expire' => (int) ($ware->expire ?? 0),
            ];
        }

        return $out;
    }

    private function stillImage(?string ...$candidates): string
    {
        foreach ($candidates as $path) {
            $path = trim((string) $path);
            if ($path === '') {
                continue;
            }
            if (preg_match('/\.(?:svga|mp4|webm|mov|json|lottie)(?:\?.*)?$/i', $path) === 1) {
                continue;
            }

            return $path;
        }

        return '';
    }

    private function prizeGroups(WeeklyStarEdition $edition, array $wares): array
    {
        $groups = [];
        foreach ($edition->rankPrizes as $prize) {
            $boards = $prize->board === 'both' ? ['sender', 'receiver'] : [$prize->board ?: 'sender'];
            foreach ($boards as $board) {
                $from = (int) $prize->rank_from;
                $to = (int) $prize->rank_to;
                $key = $board . ':' . $from . ':' . $to;
                if (! isset($groups[$board][$key])) {
                    $groups[$board][$key] = [
                        'rank_from' => $from,
                        'rank_to' => $to,
                        'label' => $from === $to ? ('TOP ' . $from) : ('TOP ' . $from . '-' . $to),
                        'coins' => 0,
                        'items' => [],
                        'notes' => [],
                    ];
                }
                $groups[$board][$key]['coins'] += max(0, (int) $prize->coins);
                $wareId = (int) ($prize->ware_id ?? 0);
                if ($wareId > 0) {
                    $ware = $wares[$wareId] ?? null;
                    $days = (int) ($prize->ware_days ?? 0);
                    if ($days <= 0 && $ware) {
                        $days = (int) ($ware['expire'] ?? 0);
                    }
                    $groups[$board][$key]['items'][] = [
                        'name' => $ware['name'] ?? $prize->prize_name,
                        'image' => $ware['image'] ?? '',
                        'type_label' => $ware['type_label'] ?? 'Item',
                        'type_icon' => $ware['type_icon'] ?? '🎁',
                        'days' => $days,
                    ];
                }
                $desc = trim((string) ($prize->description ?? ''));
                if ($desc !== '') {
                    $groups[$board][$key]['notes'][] = $desc;
                }
            }
        }

        foreach ($groups as $board => $rows) {
            uasort($rows, fn ($a, $b) => [$a['rank_from'], $a['rank_to']] <=> [$b['rank_from'], $b['rank_to']]);
            $groups[$board] = array_values($rows);
        }

        return $groups;
    }

    private function targetPrizes(WeeklyStarEdition $edition, array $wares): array
    {
        $out = [];
        foreach ($edition->targetPrizes as $prize) {
            $wareId = (int) ($prize->ware_id ?? 0);
            $ware = $wareId > 0 ? ($wares[$wareId] ?? null) : null;
            $days = (int) ($prize->ware_days ?? 0);
            if ($days <= 0 && $ware) {
                $days = (int) ($ware['expire'] ?? 0);
            }

            $out[] = [
                'board' => $prize->board,
                'board_label' => $prize->board === 'receiver' ? 'Penerima' : ($prize->board === 'both' ? 'Pengirim & Penerima' : 'Pengirim'),
                'target_value' => (int) $prize->target_value,
                'name' => (string) $prize->prize_name,
                'coins' => max(0, (int) $prize->coins),
                'item' => $ware ? [
                    'name' => $ware['name'],
                    'image' => $ware['image'],
                    'type_label' => $ware['type_label'],
                    'type_icon' => $ware['type_icon'],
                    'days' => $days,
                ] : null,
                'description' => (string) ($prize->description ?? ''),
            ];
        }

        return $out;
    }
}
