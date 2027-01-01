<?php

declare(strict_types=1);

namespace Modules\EventWeeklyStar\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use Carbon\Carbon;
use Encore\Admin\Layout\Content;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Modules\EventWeeklyStar\Entities\WeeklyStarEdition;
use Modules\EventWeeklyStar\Services\WeeklyStarService;

class WeeklyStarController extends Controller
{
    public function index(Content $content)
    {
        $editions = WeeklyStarEdition::query()
            ->withCount(['rankPrizes', 'targetPrizes', 'awards'])
            ->orderByDesc('start_at')
            ->orderByDesc('id')
            ->get();

        return $content
            ->title('Weekly Star')
            ->body(view('event_weekly_star::admin.index', compact('editions')));
    }

    public function create(Content $content)
    {
        $edition = new WeeklyStarEdition([
            'title' => 'Weekly Star',
            'status' => 'active',
            'start_at' => now('Asia/Jakarta')->startOfWeek()->setTimezone(config('app.timezone', 'UTC')),
            'end_at' => now('Asia/Jakarta')->endOfWeek()->setTimezone(config('app.timezone', 'UTC')),
        ]);
        $gifts = $this->giftOptions();
        $wares = $this->wareOptions();

        return $content
            ->title('Tambah Edisi Weekly Star')
            ->body(view('event_weekly_star::admin.form', compact('edition', 'gifts', 'wares')));
    }

    public function store(Request $request): RedirectResponse
    {
        $edition = new WeeklyStarEdition();
        $this->save($request, $edition);

        admin_toastr('Edisi Weekly Star berhasil dibuat.', 'success');

        return redirect()->route('admin.weekly-star.index');
    }

    public function edit($id, Content $content)
    {
        $edition = WeeklyStarEdition::query()->with(['rankPrizes', 'targetPrizes'])->findOrFail($id);
        $gifts = $this->giftOptions();
        $wares = $this->wareOptions();

        return $content
            ->title('Edit Edisi Weekly Star')
            ->body(view('event_weekly_star::admin.form', compact('edition', 'gifts', 'wares')));
    }

    public function update(Request $request, $id): RedirectResponse
    {
        $edition = WeeklyStarEdition::query()->findOrFail($id);
        $this->save($request, $edition);

        admin_toastr('Edisi Weekly Star berhasil diperbarui.', 'success');

        return redirect()->route('admin.weekly-star.index');
    }

    public function destroy($id): RedirectResponse
    {
        $edition = WeeklyStarEdition::query()->findOrFail($id);
        $edition->delete();

        admin_toastr('Edisi Weekly Star berhasil dihapus.', 'success');

        return redirect()->route('admin.weekly-star.index');
    }

    public function settle($id, WeeklyStarService $service): RedirectResponse
    {
        $edition = WeeklyStarEdition::query()->findOrFail($id);
        $result = $service->settle($edition, true);

        admin_toastr(
            sprintf('Settle selesai: %d hadiah dibayar, %d menunggu/manual, %d dilewati.', $result['paid'], $result['pending'], $result['skipped']),
            'success'
        );

        return redirect()->route('admin.weekly-star.awards', $edition->id);
    }

    public function awards($id, Content $content)
    {
        $edition = WeeklyStarEdition::query()->findOrFail($id);
        $awards = $edition->awards()->with('user')->paginate(100);

        return $content
            ->title('Hadiah Weekly Star — ' . $edition->title)
            ->body(view('event_weekly_star::admin.awards', compact('edition', 'awards')));
    }

    private function save(Request $request, WeeklyStarEdition $edition): void
    {
        $data = $request->validate([
            'title' => ['required', 'string', 'max:150'],
            'subtitle' => ['nullable', 'string', 'max:255'],
            'banner_url' => ['nullable', 'string', 'max:500'],
            'banner_file' => ['nullable', 'image', 'max:4096'],
            'rules_id' => ['nullable', 'string'],
            'rules_en' => ['nullable', 'string'],
            'rules_ar' => ['nullable', 'string'],
            'start_at' => ['required', 'date'],
            'end_at' => ['required', 'date', 'after:start_at'],
            'status' => ['required', 'in:active,inactive'],
            'gift_ids' => ['nullable', 'array'],
            'gift_ids.*' => ['integer'],
            'rank_prizes' => ['nullable', 'array'],
            'rank_prizes.*.board' => ['nullable', 'in:sender,receiver,both'],
            'rank_prizes.*.rank_from' => ['nullable', 'integer', 'min:1'],
            'rank_prizes.*.rank_to' => ['nullable', 'integer', 'min:1'],
            'rank_prizes.*.prize_name' => ['nullable', 'string', 'max:150'],
            'rank_prizes.*.coins' => ['nullable', 'integer', 'min:0'],
            'rank_prizes.*.ware_id' => ['nullable', 'integer'],
            'rank_prizes.*.ware_days' => ['nullable', 'integer', 'min:1'],
            'rank_prizes.*.description' => ['nullable', 'string'],
            'target_prizes' => ['nullable', 'array'],
            'target_prizes.*.board' => ['nullable', 'in:sender,receiver,both'],
            'target_prizes.*.target_value' => ['nullable', 'integer', 'min:1'],
            'target_prizes.*.prize_name' => ['nullable', 'string', 'max:150'],
            'target_prizes.*.coins' => ['nullable', 'integer', 'min:0'],
            'target_prizes.*.ware_id' => ['nullable', 'integer'],
            'target_prizes.*.ware_days' => ['nullable', 'integer', 'min:1'],
            'target_prizes.*.description' => ['nullable', 'string'],
        ]);

        $bannerUrl = $data['banner_url'] ?? null;
        if ($request->hasFile('banner_file')) {
            $file = $request->file('banner_file');
            $dir = public_path('uploads/weekly-star');
            if (! is_dir($dir)) {
                @mkdir($dir, 0775, true);
            }
            $name = now()->format('YmdHis') . '-' . Str::random(8) . '.' . $file->getClientOriginalExtension();
            $file->move($dir, $name);
            $bannerUrl = '/uploads/weekly-star/' . $name;
        }

        $timezone = config('app.timezone', 'UTC');
        $startAt = Carbon::parse($data['start_at'], 'Asia/Jakarta')->setTimezone($timezone);
        $endAt = Carbon::parse($data['end_at'], 'Asia/Jakarta')->setTimezone($timezone);

        $edition->fill([
            'title' => $data['title'],
            'subtitle' => $data['subtitle'] ?? null,
            'banner_url' => $bannerUrl,
            'rules_id' => $data['rules_id'] ?? null,
            'rules_en' => $data['rules_en'] ?? null,
            'rules_ar' => $data['rules_ar'] ?? null,
            'start_at' => $startAt,
            'end_at' => $endAt,
            'status' => $data['status'],
            'gift_ids' => array_values(array_filter(array_map('intval', $data['gift_ids'] ?? []))),
        ]);
        $edition->save();

        $this->syncHomeCarouselBanner($edition);

        $wareNames = [];
        foreach ($this->wareOptions() as $ware) {
            $wareNames[(int) $ware->id] = (string) $ware->name;
        }

        $edition->rankPrizes()->delete();
        foreach ($data['rank_prizes'] ?? [] as $row) {
            $prizeName = trim((string) ($row['prize_name'] ?? ''));
            $coins = (int) ($row['coins'] ?? 0);
            $wareId = (int) ($row['ware_id'] ?? 0);
            if ($wareId <= 0) {
                $wareId = null;
            }
            if ($prizeName === '' && $coins === 0 && $wareId === null) {
                continue;
            }
            if ($prizeName === '' && $wareId !== null) {
                $prizeName = $wareNames[$wareId] ?? ('Store item #' . $wareId);
            }
            $rankFrom = max(1, (int) ($row['rank_from'] ?? 1));
            $rankTo = max($rankFrom, (int) ($row['rank_to'] ?? $rankFrom));
            $edition->rankPrizes()->create([
                'board' => in_array($row['board'] ?? 'sender', ['sender', 'receiver', 'both'], true) ? ($row['board'] ?? 'sender') : 'sender',
                'rank_from' => $rankFrom,
                'rank_to' => $rankTo,
                'prize_name' => $prizeName !== '' ? $prizeName : 'Hadiah',
                'coins' => max(0, $coins),
                'ware_id' => $wareId,
                'ware_days' => ! empty($row['ware_days']) ? max(1, (int) $row['ware_days']) : null,
                'description' => $row['description'] ?? null,
            ]);
        }

        $edition->targetPrizes()->delete();
        foreach ($data['target_prizes'] ?? [] as $row) {
            $prizeName = trim((string) ($row['prize_name'] ?? ''));
            $coins = (int) ($row['coins'] ?? 0);
            $wareId = (int) ($row['ware_id'] ?? 0);
            if ($wareId <= 0) {
                $wareId = null;
            }
            if ($prizeName === '' && $coins === 0 && $wareId === null) {
                continue;
            }
            if ($prizeName === '' && $wareId !== null) {
                $prizeName = $wareNames[$wareId] ?? ('Store item #' . $wareId);
            }
            $target = (int) ($row['target_value'] ?? 0);
            if ($target <= 0) {
                continue;
            }
            $edition->targetPrizes()->create([
                'board' => in_array($row['board'] ?? 'sender', ['sender', 'receiver', 'both'], true) ? ($row['board'] ?? 'sender') : 'sender',
                'target_value' => $target,
                'prize_name' => $prizeName !== '' ? $prizeName : 'Hadiah Target',
                'coins' => max(0, $coins),
                'ware_id' => $wareId,
                'ware_days' => ! empty($row['ware_days']) ? max(1, (int) $row['ware_days']) : null,
                'description' => $row['description'] ?? null,
            ]);
        }
    }

    private function syncHomeCarouselBanner(WeeklyStarEdition $edition): void
    {
        if (! class_exists(\Modules\Banners\Entities\HomeCarousel::class)
            || ! class_exists(\Modules\Banners\Entities\HomeCarouselDisplay::class)
            || ! $edition->banner_url
            || $edition->status !== 'active'
            || ! $edition->end_at
            || $edition->end_at->isPast()) {
            return;
        }

        $img = str_starts_with((string) $edition->banner_url, 'http')
            ? (string) $edition->banner_url
            : url((string) $edition->banner_url);

        $carousel = \Modules\Banners\Entities\HomeCarousel::query()
            ->where('type', 'event')
            ->where('event_type', 'weekly_star')
            ->orderByDesc('id')
            ->first();

        if (! $carousel) {
            $carousel = new \Modules\Banners\Entities\HomeCarousel();
            $carousel->type = 'event';
            $carousel->event_type = 'weekly_star';
            $carousel->input = 0;
            $carousel->sort = 0;
        }

        $carousel->img = $img;
        $carousel->url = url('/events/weekly-star');
        $carousel->enable = 1;
        $carousel->save();

        $display = \Modules\Banners\Entities\HomeCarouselDisplay::query()
            ->where('home_carousel_id', $carousel->id)
            ->where('display_type', 'rooms_list')
            ->first();

        if (! $display) {
            $display = new \Modules\Banners\Entities\HomeCarouselDisplay();
            $display->home_carousel_id = $carousel->id;
            $display->display_type = 'rooms_list';
            $display->duration = 0;
            $display->duration_unit = 'lifetime';
        }

        $display->status = 1;
        $display->save();

        $display->end_at = $edition->end_at;
        $display->save();

        Cache::forever('home_carousels_ver', (string) microtime(true));
    }

    private function giftOptions(): array
    {
        try {
            return DB::table('gifts')->orderBy('sort')->orderBy('id')->get(['id', 'name', 'price'])->all();
        } catch (\Throwable) {
            return [];
        }
    }

    private function wareOptions(): array
    {
        try {
            return DB::table('wares')->whereIn('type', [4, 5, 6, 28])->orderBy('type')->orderBy('name')->get(['id', 'name', 'type', 'expire', 'show_img', 'price'])->all();
        } catch (\Throwable) {
            return [];
        }
    }
}
