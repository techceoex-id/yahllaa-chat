<?php

namespace Modules\Mall\Support;

use App\Models\User;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\Log;

class UserPackHelper
{

    public static function getColorName(?User $user) : string
    {
        if (!$user) return '';
        return \App\Support\FeatureCalls::call('vip.privilege_color', '', $user, 18);
    }

    public static function getFrameImage(?User $user) : string
    {
        if (!$user) return '';
        $ware = self::getFrameWare($user);
        return $ware?->img2 ?? ($ware?->img1 ?? '');
    }

    public static function getFrameId(?User $user) : string
    {
        if (!$user) return 0;
        $ware = self::getFrameWare($user);
        return $ware?->id ?? 0;
    }

    public static function getFrameType(?User $user) : string
    {
        if (!$user) return '';
        $ware = self::getFrameWare($user);
        return $ware?->image_type ?? '';
    }

    public static function getProfileFrameId(?User $user) : string
    {
        if (!$user) return 0;
        $ware = self::getProfileFrameWare($user);
        return $ware?->id ?? 0;
    }

    public static function getVipIcon(?User $user) : string
    {
        if (!$user) return '';
        return self::wornPack($user, 10, true)?->ware?->show_img ?? '';
    }

    /**
     * The animated picture of the worn VIP icon and the shape of the badge, for the identity row (a user answer's
     * `vip` block): `anim` (the file, '' when there is none), `anim_type`, `aspect` (width / height of the still
     * picture, null when it cannot be read). One pack read, the same pack as [getVipIcon].
     *
     * @return array{anim: string, anim_type: string, aspect: ?float}
     */
    public static function getVipIconMedia(?User $user): array
    {
        $none = ['anim' => '', 'anim_type' => '', 'aspect' => null];
        if (!$user) return $none;

        return self::iconMediaOf(self::wornPack($user, self::ICON_KIND, true)?->ware) ?? $none;
    }

    /**
     * The worn VIP icon of many users in a fixed number of reads (the users, their worn icon packs with their products, and the VIP
     * privilege levels once for all of them): the same pack [getVipIcon] picks for each, with the media of [getVipIconMedia]. The aspect of
     * a picture is read once per distinct picture path, from the cache after the first time, never per user.
     *
     * @param  int[]  $userIds
     * @return array<int, array{id: int, img: string, anim: string, anim_type: string, aspect: ?float}> by user id; a user without an icon is absent
     */
    public static function getVipIconMediaMany(array $userIds): array
    {
        // at most 50, like the rest of the identity row
        $ids = array_slice(array_values(array_unique(array_filter(array_map('intval', $userIds)))), 0, 50);
        if ($ids === []) return [];

        // the privilege switch of the icon is asked per user by wornPack: one read for all of them first, so none of the questions is a query
        \App\Support\UserPayload::value(null, 'privileges_preload', $ids, null);

        $users = User::query()->whereIn('id', $ids)
            ->with(['packs' => fn ($q) => $q->where('type', self::ICON_KIND)->where('is_used', 1), 'packs.ware'])
            ->get();

        $out = [];
        foreach ($users as $user) {
            $ware = self::wornPack($user, self::ICON_KIND, true)?->ware;
            $img = (string) ($ware?->show_img ?? '');
            if ($img === '') continue;
            $out[(int) $user->id] = ['id' => (int) $ware->id, 'img' => $img] + self::iconMediaOf($ware);
        }

        return $out;
    }

    /**
     * Every VIP icon product with its picture, product id => {img, anim, anim_type, aspect}: the key of the `vip` identity attribute ("level,productId") turns into a picture here.
     * The shape is the one getVipIconMediaMany gives a worn icon (iconMediaOf), so the two cannot differ.
     *
     * @return array<int,array{img: string, anim: string, anim_type: string, aspect: ?float}>
     */
    public static function vipIconCatalog(): array
    {
        $out = [];
        foreach (\Modules\Mall\Models\Ware::query()->where('type', self::ICON_KIND)->whereNotNull('show_img')->where('show_img', '!=', '')->where('show_img', '!=', 'NULL')->orderBy('id')->get() as $ware) {
            $out[(int) $ware->id] = ['img' => (string) $ware->show_img] + self::iconMediaOf($ware);
        }

        return $out;
    }

    /** @return array{anim: string, anim_type: string, aspect: ?float}|null */
    private static function iconMediaOf(mixed $ware): ?array
    {
        if (!$ware) return null;

        $anim = (string) ($ware->img2 ?? '');
        $anim = $anim === 'NULL' ? '' : $anim;

        return [
            'anim' => $anim,
            'anim_type' => $anim === '' ? '' : (string) ($ware->image_type ?? ''),
            'aspect' => self::stillAspect((string) ($ware->show_img ?? ''), (int) ($ware->updated_at?->getTimestamp() ?? 0)),
        ];
    }

    /** width / height of a stored picture, kept per path (a product picture does not change under the same path); a miss is kept a minute so a broken path is not read per user. */
    private static function stillAspect(string $path, int $version = 0): ?float
    {
        if ($path === '' || $path === 'NULL') return null;

        // the product's last change is part of the key: a picture replaced under the same path is measured again
        $key = 'vip_icon_aspect:' . md5($path) . ':' . $version;
        $found = \Illuminate\Support\Facades\Cache::get($key);
        if ($found !== null) return $found > 0 ? (float) $found : null;

        $aspect = 0.0;
        try {
            $disk = \Illuminate\Support\Facades\Storage::disk(config('admin.upload.disk'));
            $bytes = $disk->exists($path) ? $disk->get($path) : null;
            $info = $bytes === null ? false : @getimagesizefromstring($bytes);
            if ($info && $info[0] > 0 && $info[1] > 0) {
                $aspect = round($info[0] / $info[1], 4);
            }
        } catch (\Throwable $e) {
            $aspect = 0.0;
        }

        \Illuminate\Support\Facades\Cache::put($key, $aspect, $aspect > 0 ? 2592000 : 60);

        return $aspect > 0 ? $aspect : null;
    }

    public static function getVipImage(?User $user): string
    {
        if (!$user) return '';
        return $user->UserVip?->OVip?->img ?? '';
    }

    public static function getVipData(?User $user)
    {
        if (!$user) return null;
        return self::getPacks($user)
            ->where('type', 10)
            ->where('is_used', 1)
            ->first();
    }

    public static function getGif(?User $user)
    {
        if (!$user) return null;
        return self::getPacks($user)
            ->where('type', 22)
            ->where('is_used', 1)
            ->first();
    }

    public static function getIntroImage(?User $user) : string
    {
        if (!$user) return '';
        return self::wornPack($user, 6, false)?->ware?->show_img ?? '';
    }

    public static function getIntroFile(?User $user) : string
    {
        if (!$user) return '';
        $intro = self::getWare($user, 6);

        if (!$intro) {
            return '';
        }

        return !empty($intro->img1) && $intro->img1 !== 'NULL'
            ? $intro->img1
            : ($intro->img2 ?? '');
    }
    public static function getIntroId(?User $user) : string
    {
        if (!$user) return '';
        return self::wornPack($user, 6, false)?->ware?->id ?? '';
    }
    public static function getIntroType(?User $user) : string
    {
        if (!$user) return '';
        return self::wornPack($user, 6, true)?->ware?->image_type ?? '';
    }


    public static function getBubbleImage(?User $user) : string
    {
        if (!$user) return '';
        return self::wornPack($user, 5, true)?->ware?->show_img ?? '';
    }
    public static function getBubbleId(?User $user) : string
    {
        if (!$user) return '';
        return self::wornPack($user, 5, true)?->ware?->id ?? '';
    }


    public static function getWabbleId(?User $user) : string
    {
        if (!$user) return '';
        return self::wornPack($user, 12, true)?->ware?->id ?? '';
    }

    /**
     * Type 13 (hide country), not 17 (anonymous).
     * The settings switch does not read this field: the app takes its state from /getUserHides. The only reader is
     * the country flag in the profile header.
     * is_used is required: the user can switch 13 off, and the flag must come back.
     */
    public static function hasHideCountry(?User $user) : bool
    {
        if (!$user) return false;
        return \App\Support\FeatureCalls::call('vip.privilege_has', false, $user, 13);
    }


    /**
     * @param ?User $user
     * @return \Modules\Mall\Models\Ware|mixed|null
     */
    public static function getFrameWare(?User $user): mixed
    {
        if (!$user) return null;
        return self::getWare($user, 4);
    }

    /** the pack kind => the key of the end of its time in a user answer (`user_v1`) */
    public const EXPIRE_KEYS = [4 => 'frame_expire_at', 5 => 'bubble_expire_at', 6 => 'intro_expire_at', 28 => 'profile_frame_expire_at'];

    /**
     * When the worn pack of each timed kind ends (unix seconds, 0 = permanent), by the key of EXPIRE_KEYS: the very pack the look is drawn
     * from (wornPack, the one getFrameWare / getVipIcon ... read), so the app hides the item at the moment it ends. A kind with no worn
     * pack, or a pack whose clock has not started (expire NULL), has no key. Reads the loaded `packs`: no query per user.
     *
     * @return array<string,int>
     */
    public static function wornExpireAt(?User $user): array
    {
        if (!$user) return [];

        $out = [];
        foreach (self::EXPIRE_KEYS as $type => $key) {
            $expire = self::wornPack($user, $type, true)?->expire;
            if ($expire !== null) {
                $out[$key] = (int) $expire;
            }
        }

        return $out;
    }

    public static function getProfileFrameWare(?User $user): mixed
    {
        if (!$user) return null;
        return self::getWare($user, 28);
    }

    /**
     * The loaded collection when the relation is there, otherwise a fresh builder. With `packs` eager-loaded every
     * getter below is free; without it each one is a query, so eager-load `packs` on any path that renders more than
     * one user.
     * The end is not checked here: `packs()` carries the "expire = 0 OR expire >= now" predicate. See
     * PackExpiryEnforcementTest.
     *
     * @param ?User $user
     * @return \Illuminate\Database\Eloquent\Collection|mixed
     */
    public static function getPacks(?User $user): mixed
    {
        if (!$user) return collect();

        // Nothing keeps a user to one pack per type, so every getter below that takes ->first() needs the same order:
        // the one worn last, newest id on a tie. Without it two getters of one payload could read two different
        // packs.
        return $user->relationLoaded('packs')
            ? $user->packs->sortBy([['updated_at', 'desc'], ['id', 'desc']])->values()
            : $user->packs()->orderByDesc('updated_at')->orderByDesc('id');
    }

    /**
     * @param ?User $user
     * @param int $type
     * @return null
     */
    public static function getWare(?User $user, int $type)
    {
        if (!$user) return null;
        return self::wornPack($user, $type, true)?->ware;
    }

    /** the kinds the user's own button governs while a pack of them came with a level (frame, profile frame, bubble, entrance, wabble) */
    private const SWITCHED_KINDS = [4, 28, 5, 6, 12];

    /** the VIP icon: only a level has it, so its button governs every pack of it */
    private const ICON_KIND = 10;

    /**
     * The pack to show of a type: the first one the user's button for that privilege lets through. A pack that came with a level
     * (vip_user_id) is shown only while the privilege is held and switched on (`vip.privilege_has`, the answer is false when nobody
     * answers); what he bought or was given himself is his own and no button hides it.
     */
    private static function wornPack(User $user, int $type, bool $onlyUsed): mixed
    {
        $packs = self::getPacks($user)->where('type', $type);
        if ($onlyUsed) {
            $packs = $packs->where('is_used', true);
        }
        $packs = $packs instanceof Collection ? $packs : $packs->get();

        return $packs->first(fn ($pack) => ! self::switchedOff($user, $pack, $type));
    }

    private static function switchedOff(User $user, mixed $pack, int $type): bool
    {
        $governed = $type === self::ICON_KIND || (in_array($type, self::SWITCHED_KINDS, true) && $pack->vip_user_id !== null);

        return $governed && ! \App\Support\FeatureCalls::call('vip.privilege_has', false, $user, $type);
    }

    /**
     * $onlyUsed defaults to false on purpose: types 15 (anti ban) and 22 (upload GIF) have no on/off switch, and the
     * server's own gates (ProfileService::store) read them without is_used. Pass true only for a privilege the user
     * can switch.
     */
    public static function hasPack(?User $user, int $type, bool $onlyUsed = false): bool
    {
        if (!$user) return false;
        if (in_array($type, \Modules\Mall\Enums\WareType::behaviourTypes(), true)) {
            return \App\Support\FeatureCalls::call('vip.privilege_has', false, $user, $type);
        }
        return self::getPacks($user)
                ->where('type', $type)
                ->when($onlyUsed, fn($q) => $q->where('is_used', 1))
                ->count() > 0;
    }


}
