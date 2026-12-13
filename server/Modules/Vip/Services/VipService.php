<?php

namespace Modules\Vip\Services;

use App\Admin\Support\PanelSlots;
use App\Support\FeatureCalls;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Modules\Vip\Models\VipBagItem;
use Modules\Vip\Models\VipGift;
use Modules\Vip\Models\VipLevel;
use Modules\Vip\Models\VipPrivilege;
use Modules\Vip\Models\VipSetting;
use Modules\Vip\Models\VipWare;
use Modules\Vip\Support\VipKinds;
use RuntimeException;

class VipService
{
    private const KEY = 'vip:active:';
    private static array $memo = [];

    public static function id($user): int
    {
        return (int) (is_object($user) ? ($user->id ?? 0) : $user);
    }

    public static function setting(string $key, $default = null)
    {
        return Cache::remember('vip:setting:' . $key, 300, fn () => VipSetting::where('key', $key)->value('value')) ?? $default;
    }

    /** All valid (not expired) VIP rows of a user, highest first. */
    public static function userVips($user): array
    {
        $id = self::id($user);
        if ($id <= 0) return [];

        // No per-process memo: the app answers from more than one worker (web and jobs containers), and a worker that kept its own copy
        // served the switches it read first, so a switch the user turned off came back on when another worker replied. The shared cache
        // is the only copy, and every write forgets it.
        return Cache::remember(self::KEY . $id, 60, fn () => VipBagItem::where('user_id', $id)
            ->where(fn ($q) => $q->whereNull('expires_at')->orWhere('expires_at', '>', now()))
            ->orderByDesc('level')->get()->toArray());
    }

    /** The VIP the user shows: the worn one, else the highest valid. */
    public static function active($user): ?array
    {
        $vips = self::userVips($user);
        foreach ($vips as $v) if (! empty($v['is_worn'])) return $v;

        return $vips[0] ?? null;
    }

    public static function holdsLevel($user, int $level): bool
    {
        foreach (self::userVips($user) as $v) if ((int) $v['level'] >= $level) return true;

        return false;
    }

    public static function forget($user = null): void
    {
        if ($user === null) { self::$memo = []; return; }
        $id = self::id($user);
        unset(self::$memo[$id]);
        Cache::forget(self::KEY . $id);
    }

    /** Privilege definition: VIP table first, then PanelSlots('vip.privileges', kind) from other features. */
    public static function privilegeDef(int $level, int $kind): ?array
    {
        $row = VipPrivilege::where('level', $level)->where('kind', $kind)->first();
        if ($row) return $row->toArray();
        $slot = class_exists(PanelSlots::class) ? PanelSlots::get('vip.privileges', $kind) : null;
        if (is_array($slot) && (int) ($slot['min_level'] ?? 1) <= $level) {
            return ['kind' => $kind, 'name' => $slot['name'] ?? (VipKinds::NAMES[$kind] ?? (string) $kind),
                'mode' => $slot['mode'] ?? 'static', 'user_switch' => (bool) ($slot['user_switch'] ?? false)];
        }

        return null;
    }

    /** true only when the user holds a level with the privilege and its switch is open. */
    public static function privilegeHas($user, $kind): bool
    {
        $kind = VipKinds::of($kind);
        $vip = self::active($user);
        if (! $vip || $kind <= 0) return false;
        $def = self::privilegeDef((int) $vip['level'], $kind);
        if (! $def) return false;
        if (($def['mode'] ?? 'static') !== 'switch') return true;
        $sw = $vip['switches'] ?? [];
        if (is_string($sw)) $sw = json_decode($sw, true) ?: [];

        return (bool) ($sw[$kind] ?? $sw[(string) $kind] ?? false);
    }

    /** The row a ranking shows for a user who hid it: the anonymous picture and the gold name, whatever they really wear. */
    public const HIDE_RANKING_NAME = 'Mysterious';
    public const HIDE_RANKING_COLOR = '#FFD700,#FFF3B0,#FFB300,#FFE066';

    /** true when the user turned Hide ranking on for the VIP they wear. */
    public static function hidesRanking($user): bool
    {
        return self::privilegeHas($user, VipKinds::HIDE_RANKING);
    }

    /** The picture a hidden ranking row shows: the one uploaded for it in the panel, else the app's own empty avatar. */
    public static function hideRankingAvatar(): string
    {
        $path = trim((string) \App\Services\SettingsService::getSettingValue('hide_ranking_avatar'));

        return $path === '' ? '' : (string) getImagePath($path);
    }

    public static function privilegeItem($user, int $kind): ?array
    {
        $vip = self::active($user);

        return $vip ? self::privilegeDef((int) $vip['level'], $kind) : null;
    }

    public static function privilegeColor($user): ?string
    {
        $vip = self::active($user);
        if (! $vip || ! self::privilegeHas($user, VipKinds::NAME_COLOR)) return null;

        // the name colour lives on the Name row: the panel no longer offers a Chat Color item (message text colour is its own
        // feature and is not built). An older row saved as 'chat_color' is still read as a fallback, so no colour is lost.
        return VipWare::where('level', $vip['level'])->whereIn('item', ['name', 'chat_color'])
            ->whereNotNull('value')->where('value', '!=', '')
            ->orderByRaw("CASE WHEN item = 'name' THEN 0 ELSE 1 END")->orderBy('id')->value('value')
            ?? VipLevel::where('level', $vip['level'])->value('color');
    }

    /** vip.card($default, $what, $userId, $opts) */
    public static function card($default, string $what, $user, array $opts = [])
    {
        $vip = self::active($user);
        if (! $vip) return $default;
        $lv = VipLevel::where('level', $vip['level'])->first();
        if (! $lv || ! $lv->is_open) return $default;
        if ($what === 'ware') {
            if ((int) ($opts['type'] ?? 0) === 18 || ($opts['item'] ?? '') === 'color') {
                $c = self::privilegeColor($user);

                return $c ? ['color' => $c, 'level' => (int) $lv->level, 'isLatest' => (bool) ($opts['isLatest'] ?? false)] : $default;
            }
            $w = VipWare::where('level', $lv->level)->where('item', $opts['item'] ?? '')->first();

            return $w ? $w->toArray() : $default;
        }
        $card = [
            'level' => (int) $lv->level, 'name' => $lv->name, 'color' => $lv->color,
            'badge' => getImagePath($lv->badge_url), 'frame' => getImagePath($lv->frame_url), 'bubble' => getImagePath($lv->bubble_url),
            'entrance' => $lv->entrance_url, 'card' => $lv->card_url,
            'expires_at' => $vip['expires_at'] ?? null,
            'anonymous' => self::privilegeHas($user, VipKinds::ANONYMOUS_ENTRY),
            'has_anti_ban' => self::privilegeHas($user, VipKinds::BAN_PROTECTED),
            'room_hidden' => self::privilegeHas($user, VipKinds::HIDDEN_ROOM),
        ];

        return is_object($default) ? (object) array_merge((array) $default, $card) : $card;
    }

    public static function validIdsQuery()
    {
        return VipBagItem::query()->where(fn ($q) => $q->whereNull('expires_at')->orWhere('expires_at', '>', now()))->select('user_id');
    }

    public static function validIds(): array
    {
        return self::validIdsQuery()->distinct()->pluck('user_id')->map(fn ($i) => (int) $i)->all();
    }

    /** Grant or extend a level; returns the bag row. */
    public static function grant(int $userId, int $level, int $days, string $source = 'buy'): VipBagItem
    {
        $row = VipBagItem::firstOrNew(['user_id' => $userId, 'level' => $level]);
        $base = ($row->expires_at && $row->expires_at->isFuture()) ? $row->expires_at : now();
        $row->expires_at = $base->copy()->addDays($days);
        $row->source = $source;
        if (! $row->exists) {
            $row->switches = [];
            // A VIP that was just given comes with every privilege of its level already ON, so the one who received it has them at once
            // and can still switch any of them off in VIP Privileges. Starting them all off left a fresh VIP 7 with nothing working.
            $defs = VipPrivilege::where('level', $level)->where('mode', 'switch')->pluck('kind');
            $row->switches = $defs->mapWithKeys(fn ($k) => [(string) $k => true])->all();
        }
        // The coloured name is the one switch a VIP starts with on: a bought or gifted level colours the name at once, and the user can
        // still turn it off in VIP Privileges. Without this a fresh VIP carried every switch off and the name stayed white everywhere.
        $sw = $row->switches;
        if (is_string($sw)) {
            $sw = json_decode($sw, true) ?: [];
        }
        $sw = is_array($sw) ? $sw : [];
        if (! array_key_exists((string) VipKinds::NAME_COLOR, $sw)) {
            $sw[(string) VipKinds::NAME_COLOR] = true;
            $row->switches = $sw;
        }
        $row->save();
        self::forget($userId);
        // the same VIP also gives its badge through the medal module, for the same days (that module then lets the user wear or hide it)
        \Modules\Vip\Support\VipBadges::grant($userId, $level, $days);
        // and the frame, bubble and entrance the level points to go into the user's bag as items of this VIP. A renewal moves the VIP's
        // end, so the copies written for the old end go first and come back dated like the VIP itself.
        \Modules\Vip\Support\VipBagItems::discard((int) $row->id);
        // Buying a level buys everything under it: the frame, bubble, entrance and card of every lower level come too, dated like this VIP
        // and owned by this VIP row, so removing the VIP takes them all back with it.
        for ($lower = 1; $lower <= $level; $lower++) {
            \Modules\Vip\Support\VipBagItems::deliver($userId, (int) $row->id, $lower, $row->expires_at);
        }

        return $row;
    }

    /** Buy for self or gift; charges via wallet.charge_coins, refunds via wallet.credit_coins on failure. */
    public static function purchase($buyer, int $level, ?int $receiverId = null): VipBagItem
    {
        $lv = VipLevel::where('level', $level)->where('is_open', true)->firstOrFail();
        $receiverId ??= self::id($buyer);
        $isGift = $receiverId !== self::id($buyer);
        if (! $lv->can_buy) throw new RuntimeException('vip::vip.not_for_sale');
        if ($isGift) self::assertCanGift($buyer, $receiverId, $lv);
        $key = 'vip:' . self::id($buyer) . ':' . $level . ':' . $receiverId . ':' . now()->timestamp;
        $price = (int) $lv->price_coins;
        $charged = false;
        if ($price > 0) {
            // the wallet keeps one reason for VIP ('vip'); it answers null when the balance does not cover the price
            $paid = FeatureCalls::call('wallet.charge_coins', null, self::id($buyer), $price, 'vip', $key, $lv->name);
            if ($paid === null) throw new RuntimeException('vip::vip.no_coins');
            $charged = true;
        }
        try {
            return DB::transaction(function () use ($buyer, $receiverId, $lv, $isGift, $price, $key) {
                $row = self::grant($receiverId, (int) $lv->level, (int) $lv->days, $isGift ? 'gift' : 'buy');
                if ($isGift) {
                    VipGift::create(['sender_id' => self::id($buyer), 'receiver_id' => $receiverId,
                        'level' => $lv->level, 'days' => $lv->days, 'price_coins' => $price]);
                }
                if ($lv->award_exp > 0 && FeatureCalls::has('levels.award_exp')) {
                    FeatureCalls::call('levels.award_exp', null, self::id($buyer), 'wealth', 'vip', (int) $lv->award_exp, 'vip_exp:' . $key);
                }

                return $row;
            });
        } catch (\Throwable $e) {
            // the transaction above failed after the payment: give the coins back, never hide the original error
            if ($charged) {
                try { FeatureCalls::call('wallet.credit_coins', null, self::id($buyer), $price, 'vip_refund', $key . ':refund'); } catch (\Throwable) {}
            }
            throw $e;
        }
    }

    public static function assertCanGift($sender, int $receiverId, VipLevel $lv): void
    {
        if (! (bool) self::setting('gift_enabled', '1') || ! $lv->can_gift) throw new RuntimeException('vip::vip.gift_closed');
        if (FeatureCalls::has('profile.is_blocked') && (FeatureCalls::call('profile.is_blocked', false, $receiverId, self::id($sender))
            || FeatureCalls::call('profile.is_blocked', false, self::id($sender), $receiverId))) {
            throw new RuntimeException('vip::vip.gift_blocked');
        }
        if ((bool) self::setting('gift_friends_only', '0') && FeatureCalls::has('social.is_friend')
            && ! FeatureCalls::call('social.is_friend', false, self::id($sender), $receiverId)) {
            throw new RuntimeException('vip::vip.gift_friends_only');
        }
    }

    public static function setSwitch($user, int $kind, bool $on, ?int $level = null): bool
    {
        // a level named by the screen is the one the user holds and touched; without one, the worn VIP as before
        $vip = $level !== null
            ? collect(self::userVips($user))->firstWhere('level', $level)
            : self::active($user);
        if (! $vip) return false;
        $def = self::privilegeDef((int) $vip['level'], $kind);
        if (! $def || ($def['mode'] ?? '') !== 'switch' || empty($def['user_switch'])) return false;
        $row = VipBagItem::find($vip['id']);
        $sw = $row->switches ?? [];
        $sw[(string) $kind] = $on;
        $row->switches = $sw;
        $row->save();
        self::forget($user);
        // the name colour is an identity attribute: tell the base it changed, so the app repaints the name the moment the switch
        // is turned on or off instead of waiting for the old colour to age out
        \App\Support\IdentityAttributes::changed(self::id($user));

        return true;
    }

    public static function wear($user, int $level): bool
    {
        $id = self::id($user);
        $row = VipBagItem::where('user_id', $id)->where('level', $level)
            ->where(fn ($q) => $q->whereNull('expires_at')->orWhere('expires_at', '>', now()))->first();
        if (! $row) return false;
        VipBagItem::where('user_id', $id)->update(['is_worn' => false]);
        $row->is_worn = true;
        $row->activated_at ??= now();
        $row->save();
        self::forget($id);
        \Modules\Vip\Support\VipBagItems::deliver($id, (int) $row->id, $level, $row->expires_at, true);
        // wearing another level changes the name colour, the title and the badge: repaint now, not after the cache ages
        \App\Support\IdentityAttributes::changed($id);

        return true;
    }

    public static function neverActivated($user, int $level): bool
    {
        return VipBagItem::where('user_id', self::id($user))->where('level', $level)->whereNull('activated_at')->exists();
    }

    public static function activateOnFirstWear($user, int $level): void
    {
        VipBagItem::where('user_id', self::id($user))->where('level', $level)->whereNull('activated_at')->update(['activated_at' => now()]);
        self::forget($user);
    }

    /** Admin "dedicate": give a level for days without charging. */
    public static function dedicateLevel($model, $request, $user)
    {
        $level = (int) ($request->input('vip_level') ?? $request->input('level'));
        $days = (int) ($request->input('days') ?? self::setting('default_days', 30));

        return $level > 0 ? self::grant(self::id($user), $level, max(1, $days), 'admin') : null;
    }

    /** A VIP was taken away: every VIP look and asset goes with it, so the person has to buy VIP again. */
    public static function strip($userId): void
    {
        $userId = (int) $userId;
        if ($userId <= 0) return;

        // nothing of this person's VIP is left: the level, the badge, the title, the card, the entrance, the bubble and the privileges all come from the bag
        VipBagItem::where('user_id', $userId)->delete();
        self::forget($userId);

        // the look the app draws from the user row: a VIP frame, bubble or entrance the person wore is dropped as well
        $columns = ['dress_1', 'dress_2', 'dress_3', 'dress_4'];
        $present = array_values(array_filter($columns, fn ($c) => \Illuminate\Support\Facades\Schema::hasColumn('users', $c)));
        if ($present) {
            $update = array_fill_keys($present, 0);
            \DB::table('users')->where('id', $userId)->update($update);
        }

        // VIP wares the person held in the store go too, where the store marks them as VIP
        foreach (['packs', 'user_packs', 'f_mall__packs'] as $table) {
            if (! \Illuminate\Support\Facades\Schema::hasTable($table)) continue;
            if (! \Illuminate\Support\Facades\Schema::hasColumn($table, 'user_id')) continue;
            $vipColumn = null;
            foreach (['vip_level', 'level_vip', 'vip'] as $c) {
                if (\Illuminate\Support\Facades\Schema::hasColumn($table, $c)) { $vipColumn = $c; break; }
            }
            if ($vipColumn === null) continue;
            \DB::table($table)->where('user_id', $userId)->where($vipColumn, '>', 0)->delete();
        }
    }

    /** Every user id that holds no valid VIP any more, so the caller can strip them. */
    public static function expiredUserIds(): array
    {
        return VipBagItem::whereNotNull('expires_at')->where('expires_at', '<=', now())->distinct()->pluck('user_id')->map(fn ($i) => (int) $i)->all();
    }

    public static function deleteExpired(): int
    {
        $ids = VipBagItem::whereNotNull('expires_at')->where('expires_at', '<=', now())->pluck('user_id')->unique();
        foreach (VipBagItem::whereNotNull('expires_at')->where('expires_at', '<=', now())->get(['id']) as $gone) {
            \Modules\Vip\Support\VipBagItems::discard((int) $gone->id);
        }
        $gone = self::expiredUserIds();
        $n = VipBagItem::whereNotNull('expires_at')->where('expires_at', '<=', now())->delete();
        foreach ($gone as $uid) {
            if (VipBagItem::where('user_id', $uid)->exists()) { self::forget($uid); continue; }
            self::strip($uid);
        }
        foreach ($ids as $id) self::forget((int) $id);

        return $n;
    }

    /** Full page payload for the app: tabs VIP1-7 with identity, assets, privileges. */
    public static function page($user): array
    {
        $coin = FeatureCalls::has('wallet.coin_image_url') ? FeatureCalls::call('wallet.coin_image_url', null) : null;
        $mine = collect(self::userVips($user))->keyBy('level');
        $active = self::active($user);

        return [
            'coin_image' => $coin,
            'active_level' => $active['level'] ?? 0,
            'levels' => VipLevel::where('is_open', true)->orderBy('level')->get()->map(function ($lv) use ($mine) {
                $own = $mine->get($lv->level);
                $privs = VipPrivilege::where('level', $lv->level)->get()->map(fn ($p) => [
                    'kind' => $p->kind, 'name' => $p->name, 'icon' => $p->icon_url, 'mode' => $p->mode,
                    'user_switch' => $p->user_switch,
                    'on' => $own ? (bool) (($own['switches'] ?? [])[(string) $p->kind] ?? false) : false,
                ]);

                return [
                    'level' => $lv->level, 'name' => $lv->name, 'color' => $lv->color,
                    'price' => (int) $lv->price_coins, 'days' => (int) $lv->days,
                    'badge' => getImagePath($lv->badge_url), 'card' => getImagePath($lv->card_url),
                    'can_buy' => $lv->can_buy, 'can_gift' => $lv->can_gift,
                    'owned' => (bool) $own, 'expires_at' => $own['expires_at'] ?? null, 'worn' => (bool) ($own['is_worn'] ?? false),
                    'identity' => self::waresOf($lv->level, 'identity'),
                    'assets' => self::waresOf($lv->level, 'assets'),
                    'privileges' => $privs,
                ];
            }),
        ];
    }

    /** The rows of one section of a level; a row linked to a Store item takes that item's picture when it has none of its own. */
    private static function waresOf(int $level, string $section): array
    {
        $rows = VipWare::where('level', $level)->where('section', $section)->orderBy('sort')->get(['item', 'title', 'media_url', 'value', 'ware_id']);
        $wareIds = $rows->pluck('ware_id')->filter()->unique()->values();
        $wares = $wareIds->isEmpty() ? collect() : \DB::table('wares')->whereIn('id', $wareIds)->get(['id', 'name', 'title', 'img1', 'img2', 'img3', 'show_img'])->keyBy('id');

        return $rows->map(function ($w) use ($wares) {
            $media = $w->media_url;
            if (! $media && $w->ware_id && ($ware = $wares->get((int) $w->ware_id))) {
                $media = $ware->img2 ?: $ware->show_img ?: $ware->img1 ?: $ware->img3;
            }

            return [
                'item' => $w->item,
                'title' => $w->title ?: (string) ($wares->get((int) $w->ware_id)->title ?? ''),
                'media' => $media ? getImagePath($media) : '',
                'value' => $w->value,
            ];
        })->values()->all();
    }
}
