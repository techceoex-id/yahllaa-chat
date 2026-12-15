<?php

declare(strict_types=1);

namespace Modules\SpecialId\Http\Controllers\Api\V1;

use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Routing\Controller;
use Modules\SpecialId\Entities\SpecialIdCategory;
use Modules\SpecialId\Entities\SpecialIdWare;
use Modules\SpecialId\Services\SpecialIdPurchase;
use Modules\SpecialId\Services\SpecialIds;
use Modules\SpecialId\Support\Effects;

/** API app: daftar ID di store, ID milik user, pakai/lepas, dan kirim ke teman. */
class SpecialIdController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $userId = (int) ($request->user()?->id ?? 0);

        $categories = SpecialIdCategory::query()
            ->where('status', 1)
            ->orderBy('sort')
            ->orderBy('id')
            ->get(['id', 'name'])
            ->map(fn (SpecialIdCategory $c): array => ['id' => (int) $c->id, 'name' => (string) $c->name])
            ->all();

        $plates = [];
        foreach (\Modules\SpecialId\Entities\SpecialIdPlate::query()->get() as $pl) {
            if (trim((string) $pl->image) === '') {
                continue;
            }
            $plates[(int) $pl->level] = [
                'level' => (int) $pl->level,
                'url' => function_exists('getImagePath') ? (string) getImagePath((string) $pl->image) : asset('storage/' . ltrim((string) $pl->image, '/')),
                'type' => (string) ($pl->image_type ?: 'svga'),
            ];
        }
        $wares = SpecialIdWare::query()
            ->where('status', 1)
            ->orderBy('price')
            ->orderBy('value')
            ->get()
            ->map(function (SpecialIdWare $w) use ($plates): array {
                $owner = SpecialIds::currentOwner((int) $w->id);

                // ID yang sudah dipegang seseorang hilang dari daftar jual; pemiliknya melihatnya di "ID milikku".
                if ($owner !== null) {
                    return [];
                }

                return [
                    'id' => (int) $w->id,
                    'value' => (string) $w->value,
                    'category_id' => (int) ($w->category_id ?? 0),
                    'price' => (int) $w->price,
                    'days' => (int) $w->days,
                    'vip_level' => (int) $w->vip_level,
                    'colors' => array_values(array_filter([$w->color, $w->color2, $w->color3, $w->color4], fn ($c) => is_string($c) && trim($c) !== '')),
                    'effect' => Effects::valid((string) $w->effect),
                    'capsule_colors' => array_values(array_filter([$w->capsule_color, $w->capsule_color2], fn ($c) => is_string($c) && trim($c) !== '')),
                    'capsule_radius' => (int) ($w->capsule_radius ?? 20),
                    'shine_style' => in_array((string) ($w->shine_style ?? 'sweep'), ['sweep', 'orbit'], true) ? (string) $w->shine_style : 'sweep',
                    'shine_color' => (string) ($w->shine_color ?: '#FFFFFF'),
                    'shine_seconds' => max(1, (int) ($w->shine_speed ?? 3)),
                    'plate_level' => (int) $w->plate_level,
                    'plate' => $plates[(int) $w->plate_level] ?? null,
                    'for_sale' => (int) $w->for_sale === 1,
                    'taken' => $owner !== null,
                    'taken_until' => $owner?->expires_at ? \Illuminate\Support\Carbon::parse((string) $owner->expires_at)->toIso8601String() : null,
                ];
            })
            ->filter(fn (array $row): bool => $row !== [])
            ->values()
            ->all();

        return response()->json([
            'code' => 1,
            'data' => [
                'categories' => $categories,
                'wares' => $wares,
                'worn' => $userId > 0 ? SpecialIds::wornFor($userId) : null,
                'mine' => $userId > 0 ? SpecialIds::mine($userId) : [],
            ],
        ]);
    }

    public function wear(Request $request): JsonResponse
    {
        $userId = (int) ($request->user()?->id ?? 0);
        [$ok, $message] = SpecialIds::wear($userId, (int) $request->input('owner_id', 0));

        return response()->json(['code' => $ok ? 1 : 0, 'message' => $message, 'data' => $ok ? SpecialIds::wornFor($userId) : null]);
    }

    public function takeOff(Request $request): JsonResponse
    {
        $userId = (int) ($request->user()?->id ?? 0);
        SpecialIds::takeOff($userId);

        return response()->json(['code' => 1, 'message' => 'ID dilepas', 'data' => null]);
    }

    /** Beli ID dengan koin. Koin tidak dipotong kalau ID sudah ada pemiliknya atau kategorinya ditutup. */
    public function buy(Request $request): JsonResponse
    {
        $user = $request->user();
        if ($user === null) {
            return response()->json(['code' => 0, 'message' => 'Belum masuk', 'data' => null], 401);
        }

        $result = app(SpecialIdPurchase::class)->buy($user, (int) $request->input('ware_id', 0));

        return response()->json([
            'code' => $result['ok'] ? 1 : 0,
            'message' => $result['message'],
            'data' => $result['ok'] ? ['worn' => SpecialIds::wornFor((int) $user->id), 'mine' => SpecialIds::mine((int) $user->id)] : null,
        ], $result['ok'] ? 200 : 422);
    }

    public function send(Request $request): JsonResponse
    {
        $userId = (int) ($request->user()?->id ?? 0);
        [$ok, $message] = SpecialIds::send($userId, (int) $request->input('owner_id', 0), (int) $request->input('to_user_id', 0));

        return response()->json(['code' => $ok ? 1 : 0, 'message' => $message, 'data' => null]);
    }
}
