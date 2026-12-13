<?php

namespace Modules\Vip\Http\Controllers\Api;

use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Routing\Controller;
use Modules\Vip\Models\VipGift;
use Modules\Vip\Services\VipService;

class VipController extends Controller
{
    private function ok($data = null, string $msg = 'ok'): JsonResponse
    {
        return response()->json(['status' => true, 'message' => $msg, 'data' => $data]);
    }

    private function fail(\Throwable $e): JsonResponse
    {
        $m = $e->getMessage();

        return response()->json(['status' => false, 'message' => str_starts_with($m, 'vip::') ? __($m) : __('vip::vip.failed'), 'data' => null], 422);
    }

    public function index(Request $r): JsonResponse
    {
        return $this->ok(VipService::page($r->user()));
    }

    public function buy(Request $r): JsonResponse
    {
        $d = $r->validate(['level' => 'required|integer|between:1,7']);
        try { VipService::purchase($r->user(), (int) $d['level']); } catch (\Throwable $e) { return $this->fail($e); }

        return $this->ok(VipService::page($r->user()), __('vip::vip.bought'));
    }

    public function gift(Request $r): JsonResponse
    {
        $d = $r->validate(['level' => 'required|integer|between:1,7', 'user_id' => 'required|integer|min:1']);
        try { VipService::purchase($r->user(), (int) $d['level'], (int) $d['user_id']); } catch (\Throwable $e) { return $this->fail($e); }

        return $this->ok(null, __('vip::vip.gifted'));
    }

    public function wear(Request $r): JsonResponse
    {
        $d = $r->validate(['level' => 'required|integer|between:1,7']);

        return VipService::wear($r->user(), (int) $d['level']) ? $this->ok(VipService::page($r->user())) : $this->fail(new \RuntimeException('vip::vip.not_owned'));
    }

    public function switch(Request $r): JsonResponse
    {
        $d = $r->validate(['kind' => 'required|integer', 'on' => 'required|boolean', 'level' => 'nullable|integer|between:1,7']);

        // the privileges screen lists a switch under each VIP level and sends that level: the switch of THAT level is the one changed,
        // worn or not (before, only the worn VIP could be changed, so a VIP that was not worn kept its switch on after being turned off)
        return VipService::setSwitch($r->user(), (int) $d['kind'], (bool) $d['on'], isset($d['level']) ? (int) $d['level'] : null)
            ? $this->ok() : $this->fail(new \RuntimeException('vip::vip.no_privilege'));
    }

    public function gifts(Request $r): JsonResponse
    {
        $id = (int) $r->user()->id;
        $rows = VipGift::where('sender_id', $id)->orWhere('receiver_id', $id)->latest()->limit(50)->get();
        $names = \DB::table('users')->whereIn('id', $rows->pluck('sender_id')->merge($rows->pluck('receiver_id'))->unique())
            ->pluck('name', 'id');

        return $this->ok($rows->map(fn ($g) => [
            'id' => $g->id,
            'direction' => (int) $g->sender_id === $id ? 'sent' : 'received',
            'level' => (int) $g->level,
            'days' => (int) $g->days,
            'price' => (int) $g->price_coins,
            'user_id' => (int) $g->sender_id === $id ? (int) $g->receiver_id : (int) $g->sender_id,
            'user_name' => (string) ($names[(int) $g->sender_id === $id ? $g->receiver_id : $g->sender_id] ?? ''),
            'at' => optional($g->created_at)->toIso8601String(),
        ])->values());
    }

    /** The VIPs this user holds (valid ones), newest expiry first: the bag. */
    public function bag(Request $r): JsonResponse
    {
        $names = \Modules\Vip\Models\VipLevel::pluck('name', 'level');

        return $this->ok(collect(VipService::userVips($r->user()))->map(fn ($v) => [
            'level' => (int) $v['level'],
            'name' => (string) ($names[$v['level']] ?? 'VIP ' . $v['level']),
            'expires_at' => $v['expires_at'] ?? null,
            'worn' => ! empty($v['is_worn']),
            'source' => (string) ($v['source'] ?? ''),
        ])->values());
    }

    /** The options the panel's VIP Settings page decides, read by the app (gifting open, friends only, the daily bonus). */
    public function settings(Request $r): JsonResponse
    {
        return $this->ok([
            'gift_enabled' => (bool) VipService::setting('gift_enabled', '1'),
            'gift_friends_only' => (bool) VipService::setting('gift_friends_only', '0'),
            'default_days' => (int) VipService::setting('default_days', 30),
        ]);
    }

    /** The title or name plate each of these users shows next to their name (ids=1,2,3), from the VIP they wear. */
    public function identity(Request $r): JsonResponse
    {
        $ids = collect(explode(',', (string) $r->query('ids', '')))->map(fn ($i) => (int) trim($i))->filter(fn ($i) => $i > 0)->unique()->take(50);
        $out = [];
        foreach ($ids as $uid) {
            $vip = VipService::active($uid);
            if (! $vip) continue;
            $ware = \Modules\Vip\Models\VipWare::where('level', (int) $vip['level'])->where('item', 'title')->first();
            $image = $ware && $ware->media_url ? getImagePath($ware->media_url) : '';
            $text = trim((string) ($ware->value ?? ''));
            // the title follows the VIP the user wears: an empty Title row still shows "VIP<level>", so wearing VIP 1 reads VIP1 and
            // wearing VIP 7 reads VIP7 without the admin filling a row per level. A title written or uploaded in the panel wins.
            if ($image === '' && $text === '') {
                $text = 'VIP' . (int) $vip['level'];
            }
            $out[(string) $uid] = [[
                'image' => $image,
                'text' => $text,
                'level' => (int) $vip['level'],
            ]];
        }

        return $this->ok($out);
    }
}
