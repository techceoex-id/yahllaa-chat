<?php

declare(strict_types=1);

namespace Modules\EventWeeklyStar\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use Encore\Admin\Layout\Content;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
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
            'start_at' => now()->startOfWeek(),
            'end_at' => now()->endOfWeek(),
        ]);
        $gifts = $this->giftOptions();

        return $content
            ->title('Tambah Edisi Weekly Star')
            ->body(view('event_weekly_star::admin.form', compact('edition', 'gifts')));
    }

    public function store(Request $request): RedirectResponse
    {
        $edition = new WeeklyStarEdition();
        $this->save($request, $edition);

        return redirect()->route('admin.weekly-star.index')->with('success', 'Edisi Weekly Star berhasil dibuat.');
    }

    public function edit($id, Content $content)
    {
        $edition = WeeklyStarEdition::query()->with(['rankPrizes', 'targetPrizes'])->findOrFail($id);
        $gifts = $this->giftOptions();

        return $content
            ->title('Edit Edisi Weekly Star')
            ->body(view('event_weekly_star::admin.form', compact('edition', 'gifts')));
    }

    public function update(Request $request, $id): RedirectResponse
    {
        $edition = WeeklyStarEdition::query()->findOrFail($id);
        $this->save($request, $edition);

        return redirect()->route('admin.weekly-star.index')->with('success', 'Edisi Weekly Star berhasil diperbarui.');
    }

    public function destroy($id): RedirectResponse
    {
        $edition = WeeklyStarEdition::query()->findOrFail($id);
        $edition->delete();

        return redirect()->route('admin.weekly-star.index')->with('success', 'Edisi Weekly Star berhasil dihapus.');
    }

    public function settle($id, WeeklyStarService $service): RedirectResponse
    {
        $edition = WeeklyStarEdition::query()->findOrFail($id);
        $result = $service->settle($edition, true);

        return redirect()->route('admin.weekly-star.awards', $edition->id)->with(
            'success',
            sprintf('Settle selesai: %d hadiah dibayar, %d menunggu/manual, %d dilewati.', $result['paid'], $result['pending'], $result['skipped'])
        );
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
            'rank_prizes.*.description' => ['nullable', 'string'],
            'target_prizes' => ['nullable', 'array'],
            'target_prizes.*.board' => ['nullable', 'in:sender,receiver,both'],
            'target_prizes.*.target_value' => ['nullable', 'integer', 'min:1'],
            'target_prizes.*.prize_name' => ['nullable', 'string', 'max:150'],
            'target_prizes.*.coins' => ['nullable', 'integer', 'min:0'],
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

        $edition->fill([
            'title' => $data['title'],
            'subtitle' => $data['subtitle'] ?? null,
            'banner_url' => $bannerUrl,
            'rules_id' => $data['rules_id'] ?? null,
            'rules_en' => $data['rules_en'] ?? null,
            'rules_ar' => $data['rules_ar'] ?? null,
            'start_at' => $data['start_at'],
            'end_at' => $data['end_at'],
            'status' => $data['status'],
            'gift_ids' => array_values(array_filter(array_map('intval', $data['gift_ids'] ?? []))),
        ]);
        $edition->save();

        $edition->rankPrizes()->delete();
        foreach ($data['rank_prizes'] ?? [] as $row) {
            $prizeName = trim((string) ($row['prize_name'] ?? ''));
            $coins = (int) ($row['coins'] ?? 0);
            if ($prizeName === '' && $coins === 0) {
                continue;
            }
            $rankFrom = max(1, (int) ($row['rank_from'] ?? 1));
            $rankTo = max($rankFrom, (int) ($row['rank_to'] ?? $rankFrom));
            $edition->rankPrizes()->create([
                'board' => in_array($row['board'] ?? 'sender', ['sender', 'receiver', 'both'], true) ? ($row['board'] ?? 'sender') : 'sender',
                'rank_from' => $rankFrom,
                'rank_to' => $rankTo,
                'prize_name' => $prizeName !== '' ? $prizeName : 'Hadiah',
                'coins' => max(0, $coins),
                'description' => $row['description'] ?? null,
            ]);
        }

        $edition->targetPrizes()->delete();
        foreach ($data['target_prizes'] ?? [] as $row) {
            $prizeName = trim((string) ($row['prize_name'] ?? ''));
            $coins = (int) ($row['coins'] ?? 0);
            if ($prizeName === '' && $coins === 0) {
                continue;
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
                'description' => $row['description'] ?? null,
            ]);
        }
    }

    private function giftOptions(): array
    {
        try {
            return DB::table('gifts')->orderBy('sort')->orderBy('id')->get(['id', 'name', 'price'])->all();
        } catch (\Throwable) {
            return [];
        }
    }
}
