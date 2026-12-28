<?php

declare(strict_types=1);

namespace Modules\LuckyBox\Http\Controllers\Api;

use App\Helpers\Common;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Routing\Controller;
use Modules\LuckyBox\Entities\Box;
use Modules\LuckyBox\Entities\BoxPick;
use Modules\LuckyBox\Entities\BoxUse;
use Modules\LuckyBox\Exceptions\LuckyBoxException;
use Modules\LuckyBox\Http\Resources\BoxUseResource;
use Modules\LuckyBox\Services\LuckyBoxService;
use Modules\LuckyBox\Services\LuckyBoxSettings;

/** API aplikasi Lucky Box: konfigurasi, kotak terbuka, kirim, tangkap/ikut, dan riwayat. */
class BoxController extends Controller
{
    public function config(): JsonResponse
    {
        $types = Box::query()
            ->with('quantities')
            ->where('enabled', 1)
            ->orderBy('sort')
            ->orderBy('id')
            ->get()
            ->map(fn (Box $box): array => [
                'id' => (int) $box->id,
                'name' => (string) $box->name,
                'type' => (int) $box->type,
                'coins' => (int) $box->coins,
                'users_num' => (int) $box->users_num,
                'duration_hours' => (int) $box->duration_hours,
                'duration_minutes' => (int) ($box->duration_minutes ?: ((int) $box->duration_hours * 60)),
                'quantities' => $box->quantities->pluck('users_num')->map(fn ($v): int => (int) $v)->filter(fn (int $v): bool => $v > 0)->values()->all(),
                'image' => (string) ($box->image ?? ''),
                'image_url' => $box->image ? (string) getImagePath((string) $box->image) : '',
                'enabled' => (bool) $box->enabled,
                'sort' => (int) $box->sort,
            ])
            ->values()
            ->all();

        return Common::apiResponse(true, 'successfully', [
            'settings' => LuckyBoxSettings::payload(),
            'types' => $types,
        ]);
    }

    public function open(Request $request): JsonResponse
    {
        $viewerId = (int) ($request->user()?->id ?? 0);
        $venueId = $request->query('venue_id');
        $now = now()->timestamp;

        $query = BoxUse::query()
            ->with(['user' => fn ($q) => $q->select(['id', 'name', 'uid']), 'box'])
            ->where('is_closed', 0)
            ->where('not_used_num', '>', 0)
            ->where('end_at', '>=', $now)
            ->whereDoesntHave('picks', fn ($q) => $q->where('user_id', $viewerId));

        if ($venueId !== null && $venueId !== '') {
            $query->where('venue_id', (int) $venueId);
        } else {
            $query->whereNull('venue_id');
        }
        // Pengirim juga melihat kotaknya sendiri (dan tetap bisa mengklaimnya), selama belum pernah ia klaim.
        $boxes = $query->orderByDesc('id')->limit(100)->get();

        $list = $boxes->map(fn (BoxUse $use): array => BoxUseResource::payload($use, $viewerId ?: null))->values()->all();

        return Common::apiResponse(true, 'successfully', [
            'boxes' => $list,
            'banner' => LuckyBoxService::latestSuperBanner(),
            'server_time' => $now,
        ]);
    }

    public function send(Request $request): JsonResponse
    {
        $user = $request->user();
        if (! $user instanceof User) {
            return Common::apiResponse(false, 'unauthenticated', null, 401);
        }

        $data = $request->validate([
            'box_id' => ['required', 'integer', 'min:1'],
            'count' => ['nullable', 'integer', 'min:1', 'max:1000'],
            'venue_id' => ['nullable', 'integer', 'min:1'],
            'from_venue_id' => ['nullable', 'integer', 'min:1'],
        ]);

        try {
            $result = LuckyBoxService::send(
                $user,
                (int) $data['box_id'],
                (int) ($data['count'] ?? 0) ?: 1,
                isset($data['venue_id']) ? (int) $data['venue_id'] : null,
                isset($data['from_venue_id']) ? (int) $data['from_venue_id'] : null,
            );
        } catch (LuckyBoxException $e) {
            return Common::apiResponse(false, $e->getMessage());
        }

        $use = $result['use']->load(['user', 'box']);

        return Common::apiResponse(true, __('luckybox::feature.send_success'), [
            'box' => BoxUseResource::payload($use, (int) $user->id),
            'balance' => (int) $result['balance'],
        ]);
    }

    public function pick(Request $request): JsonResponse
    {
        $user = $request->user();
        if (! $user instanceof User) {
            return Common::apiResponse(false, 'unauthenticated', null, 401);
        }

        $data = $request->validate([
            'box_use_id' => ['required', 'integer', 'min:1'],
        ]);

        try {
            $result = LuckyBoxService::pick($user, (int) $data['box_use_id']);
        } catch (LuckyBoxException $e) {
            return Common::apiResponse(false, $e->getMessage());
        }

        $use = $result['box']->load(['user', 'box']);
        $message = $result['type'] === 'super'
            ? __('luckybox::feature.joined_super')
            : __('luckybox::feature.pick_success', ['coins' => number_format($result['coins'])]);

        return Common::apiResponse(true, $message, [
            'box' => BoxUseResource::payload($use, (int) $user->id),
            'type' => $result['type'],
            'coins' => (int) $result['coins'],
            'closed' => (bool) $result['closed'],
            'is_biggest' => (bool) ($result['is_biggest'] ?? false),
            'balance' => $result['balance'] ?? null,
        ]);
    }

    public function history(Request $request): JsonResponse
    {
        $user = $request->user();
        if (! $user instanceof User) {
            return Common::apiResponse(false, 'unauthenticated', null, 401);
        }
        $userId = (int) $user->id;

        $sent = BoxUse::query()
            ->with(['user' => fn ($q) => $q->select(['id', 'name', 'uid']), 'box'])
            ->where('user_id', $userId)
            ->orderByDesc('id')
            ->limit(30)
            ->get()
            ->map(fn (BoxUse $use): array => BoxUseResource::payload($use, $userId))
            ->values()
            ->all();

        $picked = BoxPick::query()
            ->with(['boxUse.user' => fn ($q) => $q->select(['id', 'name', 'uid']), 'boxUse.box'])
            ->where('user_id', $userId)
            ->orderByDesc('id')
            ->limit(30)
            ->get()
            ->filter(fn (BoxPick $pick): bool => $pick->boxUse !== null)
            ->map(fn (BoxPick $pick): array => array_merge(
                BoxUseResource::payload($pick->boxUse, $userId),
                ['my_pick' => ['coins' => (int) $pick->coins, 'is_winner' => (bool) $pick->is_winner, 'is_biggest' => (bool) $pick->is_biggest]],
            ))
            ->values()
            ->all();

        return Common::apiResponse(true, 'successfully', [
            'sent' => $sent,
            'picked' => $picked,
        ]);
    }
}
