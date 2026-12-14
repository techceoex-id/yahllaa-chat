<?php

namespace Modules\Mall\Services;

use Modules\Mall\Contracts\VipBag;
use App\Models\User;
use Modules\Mall\Models\Pack;
use Modules\Mall\Models\Ware;
use Modules\Mall\Repositories\PackRepository;
use Modules\Mall\Services\Wear\PackEligibility;
use Modules\Mall\Services\Wear\WearService;
use Modules\Mall\Services\Wear\WearSource;
use Modules\Mall\Support\UserPackHelper;

/**
 * The real VipBag: every pack write of the VIP feature. A pack of a subscription is the pack whose `vip_user_id` is
 * the subscription's id.
 */
final class EloquentVipBag implements VipBag
{
    public function wearable(int $type): bool
    {
        return WearService::isWearable($type);
    }

    public function stage(User $user, int $userVipId, int $level, array $types, int $days, string $receiveType): void
    {
        foreach ($types as $type) {
            if (! WearService::isWearable($type)) {
                continue;
            }
            $ware = Ware::whereIn('get_type', [1, 4, 6])->where('level', $level)->where('type', $type)->first();
            if (! $ware) {
                continue;
            }
            Pack::create([
                'user_id'      => $user->id,
                'get_type'     => 1,
                'type'         => $ware->type,
                'target_id'    => $ware->id,
                'num'          => 1,
                'expire'       => null,
                'days'         => $days,
                'use_num'      => WearService::initialUseNum((int) $ware->type, $ware->num),
                'vip_user_id'  => $userVipId,
                'using'        => 0,
                'receive_type' => $receiveType,
            ]);
        }
    }

    public function give(User $user, int $userVipId, int $level, array $types, string $receiveType, int $endsAt, bool $vipIsOn): void
    {
        // 1 = a VIP-only ware; 4/6 = a store item the level points to.
        $wares = Ware::whereIn('get_type', [1, 4, 6])
            ->where('enable', 1)
            ->where('level', $level)
            ->whereIn('type', $types)
            ->where('is_active_for_vip', 1)
            ->get();

        foreach ($wares as $ware) {
            $this->giveOne($ware, $user, $userVipId, $receiveType, $endsAt, $vipIsOn);
        }
    }

    private function giveOne($ware, User $user, int $userVipId, string $receiveType, int $endsAt, bool $vipIsOn): void
    {
        // A VIP's items live exactly as long as the VIP. A VIP with no days left writes no pack and dresses nothing.
        // Items of a VIP bought past the ceiling end at the ceiling, so the activation never fails after the payment.
        $expireTimestamp = min($endsAt, \App\Support\DayCount::horizon());

        if ((int) $expireTimestamp <= now()->timestamp) {
            \Log::warning('VipCommon: no VIP time left, ware pack not granted', [
                'user_id' => $user->id, 'ware_id' => $ware->id, 'user_vip_id' => $userVipId,
            ]);

            return;
        }

        $ended = Pack::query()
            ->where('user_id', $user->id)
            ->where('expire', '<', now()->timestamp)
            ->where('expire', '!=', 0);
        \Modules\Mall\Support\IdentityLook::around($ended, fn () => $ended->delete());

        $existingPack = Pack::query()
            ->where('user_id', $user->id)
            ->where('get_type', 1)
            ->where('target_id', $ware->id)
            ->where('vip_user_id', $userVipId)
            ->where(function ($q) {
                $q->where('expire', '>=', now()->timestamp)
                    ->orWhere('expire', 0)
                    ->orWhereNull('expire');   // the item staged at the purchase, opened now
            })->first();

        if ($existingPack) {
            $pack = $existingPack;
            if ($pack->expire === null) {
                $pack->update(['expire' => $expireTimestamp, 'using' => 1]);   // the clock of the item is the subscription's
            }
        } else {
            $pack = Pack::create([
                'user_id'     => $user->id,
                // `packs.get_type` records how the USER got this copy, not the ware's own get_type: always 1 here.
                // Writing $ware->get_type would miss the existingPack lookup above and add a new row on every
                // activation.
                'get_type'    => 1,
                'type'        => $ware->type,
                'target_id'   => $ware->id,
                'num'         => 1,
                'expire'      => $expireTimestamp,
                'use_num'     => WearService::initialUseNum((int) $ware->type, $ware->num),
                'vip_user_id' => $userVipId,
                'using'       => 1,
                'receive_type' => $receiveType,
            ]);
        }

        // A VIP that is on puts its item on through the one writer: the pack, the others of its type and
        // users.dress_N in one step. A wear that cannot happen is logged and the VIP stands. A pack with no slot
        // (icon, colour ...) follows the VIP's switch.
        $this->setPackOn(app(WearService::class), $user, $pack, $vipIsOn);
    }

    public function putOnAll(User $user, int $userVipId): void
    {
        // The main button puts ALL of the VIP's items on. Each wearable type goes through the one writer; a privilege
        // with no slot is switched on. A pack that no longer holds its item is left as it is.
        $wear = app(WearService::class);
        foreach (Pack::query()->where('vip_user_id', $userVipId)->get() as $pack) {
            if (! PackEligibility::holdsItem($pack, false)) {
                continue;
            }
            if (WearService::isWearable((int) $pack->type)) {
                if ((int) $pack->is_used !== 1 || $wear->worn($user, (int) $pack->type)?->id !== $pack->id) {
                    $wear->wearQuietly($user, $pack, WearSource::Vip);
                }
            } elseif ((int) $pack->is_used !== 1) {
                $wear->switchPrivilege($user, $pack, true);
            }
        }
    }

    public function takeOffAll(int $userVipId, int $ownerId): void
    {
        // Every worn item is taken off through the one writer, so users.dress_N follows; a privilege with no slot
        // (icon, colour ...) is switched off.
        $owner = User::find($ownerId);
        $wear = app(WearService::class);
        foreach (Pack::query()->where('vip_user_id', $userVipId)->where('is_used', 1)->get() as $pack) {
            if ($owner && WearService::isWearable((int) $pack->type)) {
                $wear->unwear($owner, $pack, WearSource::Vip);
            } elseif ($owner) {
                $wear->switchPrivilege($owner, $pack, false);
            }
        }
        // what the bag still has on may now show again: make the columns say what the packs say
        $types = $owner ? Pack::query()->where('vip_user_id', $userVipId)->whereIn('type', WearService::wearableTypes())->pluck('type')->unique()->all() : [];
        foreach ($types as $type) {
            $wear->refresh($owner, (int) $type);
        }
    }

    public function takeOffOthers(User $user, int $exceptUserVipId, array $types): void
    {
        // What an earlier VIP still has on goes off through the one writer, so users.dress_N follows.
        $wear = app(WearService::class);
        $stillOn = Pack::where('get_type', 1)
            ->where('user_id', $user->id)
            ->whereIn('type', $types)
            ->where('vip_user_id', '!=', $exceptUserVipId)
            ->where('is_used', 1)
            ->get();
        foreach ($stillOn as $pack) {
            $this->setPackOn($wear, $user, $pack, false);
        }
    }

    public function discardAll(int $userVipId, bool $onlyGranted = false): void
    {
        // vip_user_id ties a pack to THIS exact subscription, so it cannot reach another active VIP's packs (different vip_user_id) or a purchased
        // copy of the same ware (get_type != 1). Packs granted before vip_user_id existed carry NULL there and are legacy, untouched.
        $packs = Pack::query()->where('vip_user_id', $userVipId)->when($onlyGranted, fn ($q) => $q->where('get_type', 1));
        \Modules\Mall\Support\IdentityLook::around($packs, fn () => $packs->delete());
    }

    public function discardOf(int $userVipId, int $userId, string $receiveType): void
    {
        $packs = Pack::where('vip_user_id', $userVipId)
            ->where('receive_type', $receiveType)
            ->where('user_id', $userId);
        \Modules\Mall\Support\IdentityLook::around($packs, fn () => $packs->delete());
    }

    public function lockItems(int $userVipId): void
    {
        Pack::query()->where('vip_user_id', $userVipId)->lockForUpdate()->pluck('id');
    }

    public function moveItems(int $userVipId, int $toUserId): void
    {
        // the frames of the subscription change hands: both users look different now
        $packs = Pack::query()->where('vip_user_id', $userVipId);
        $from = \Modules\Mall\Support\IdentityLook::wornFrameOwners($packs);
        $packs->update(['user_id' => $toUserId]);
        if ($from !== []) {
            \Modules\Mall\Support\IdentityLook::changedMany([...$from, $toUserId]);
        }
    }

    public function sweepExpired(): void
    {
        app(PackRepository::class)->deleteExpirePack();
    }

    public function switchPrivilege(User $user, int $userVipId, int $level, int $type, bool $on): bool
    {
        $packQuery = Pack::where('user_id', $user->id)
            ->where('vip_user_id', $userVipId)
            ->whereHas('ware', fn ($q) => $q->where('level', $level))
            ->where(fn ($q) => $q->where('expire', 0)->orWhere('expire', '>=', now()->timestamp))
            ->where('type', $type);

        if (! $on) {
            $packQuery->where('is_used', 1);
        }

        $pack = $packQuery->first();
        if (! $pack) {
            return false;
        }

        app(WearService::class)->switchPrivilege($user, $pack, $on, true);

        return true;
    }

    public function worn(User $user, int $type): ?object
    {
        return app(WearService::class)->worn($user, $type);
    }

    public function vipIcon(User $user): string
    {
        return UserPackHelper::getVipIcon($user);
    }

    public function coloredName(User $user): string
    {
        return UserPackHelper::getColorName($user);
    }

    /**
     * A VIP's pack follows the VIP's main switch, through the one writer. A grant is not a use the user made, so wearing it does not count one.
     * A worn type goes through wear / unwear (the column follows), a privilege with no slot through the plain switch.
     */
    private function setPackOn(WearService $wear, User $user, Pack $pack, bool $on): void
    {
        if (WearService::isWearable((int) $pack->type)) {
            $on
                ? $wear->wearQuietly($user, $pack, WearSource::Vip, false)
                : $wear->unwear($user, $pack, WearSource::Vip);

            return;
        }

        if ((int) $pack->is_used !== ($on ? 1 : 0)) {
            $wear->switchPrivilege($user, $pack, $on);
        }
    }
}
