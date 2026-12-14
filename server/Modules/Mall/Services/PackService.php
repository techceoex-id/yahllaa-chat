<?php

namespace Modules\Mall\Services;

use Exception;

use App\Models\User;
use Modules\Mall\Repositories\PackRepository;
use Modules\Mall\Services\Wear\WearService;
use Illuminate\Database\Eloquent\Collection;


/** The bag's reads and its wear / take-off entry points (the controller's service). */
class PackService
{
    public function __construct(
        private readonly PackRepository $packRepository,
    ) {}


    /**
     * What GET my_pack serves. Type 2 (gifts in the bag) is not here: a pack has no `gift` relation, and the app
     * never asks for it.
     */
    public const BAG_TYPES = [1, 3, 4, 5, 6, 12, 22, 28];

    /** @return list<int> */
    public static function bagTypes(): array
    {
        return self::BAG_TYPES;
    }

    public function userPack($request): mixed
    {
        // The caller's own packs, never another user's: a pack row carries who gifted it and what it cost. Ended rows
        // are hidden by the reads below and deleted by packs:delete-expired on the schedule.
        $userId = $request->user()->id;
        $type = $request->type;
        if (!in_array($type, self::bagTypes())) throw new \Exception('type not found');
        if ($type == 22) {
            // Ended (expire != 0 and in the past) is not shown.
            $data = collect(\App\Support\FeatureCalls::call('vip.user_vips', [], $userId))
                ->filter(fn ($vip) => (int) $vip->expire === 0 || (int) $vip->expire >= time())
                ->values();
        } else {
            $data = $this->packRepository->packsJoinWithWare($userId, $type, ['user']);
        }
        return  $data;
    }


    public function usedPack($user, $itemId)
    {
        $supportedTypes = \Modules\Mall\Services\Wear\WearService::WEARABLE;
        $pack = $this->packRepository->getByUserId($user->id, $itemId);

        if (!$pack) {
            throw new Exception('Item not found');
        }

        if (!in_array($pack->type, $supportedTypes)) {
            throw new Exception('Unusable item');
        }

        // The one writer of what a user wears: it takes every other pack of the type off, starts this pack's clock on
        // its first wear and writes users.dress_N in the same transaction. A pack that has ended cannot be worn.
        try {
            app(\Modules\Mall\Services\Wear\WearService::class)->wear($user, $pack, \Modules\Mall\Services\Wear\WearSource::Bag);
        } catch (\Modules\Mall\Services\Wear\WearException) {
            throw new Exception('Item not found');
        }

        return $pack->target_id;
    }



    /**
     * Take off what the user wears in dress slot $type (1..4). The slot is validated by the caller.
     * $itemId comes from the request, so it is looked up WITH the caller's id, before the slot is cleared: a refused
     * request changes nothing.
     *
     * @return bool false when $itemId is not a pack of this user (the caller answers 404)
     */
    public function updateDress($user, $type, $itemId)
    {
        $pack = null;
        if ($itemId) {
            $pack = $this->packRepository->getByUserId($user->id, $itemId);
            if (! $pack) {
                return false;
            }
        }

        // Slots 28 (the profile frame) and 12 (the wabble) are named by their pack type and have no dress column, so
        // only the pack is switched off, and only a pack of that very type.
        if (in_array((int) $type, [12, 28], true)) {
            if (! $pack || (int) $pack->type !== (int) $type) {
                return false;
            }
            app(\Modules\Mall\Services\Wear\WearService::class)->unwear($user, $pack, \Modules\Mall\Services\Wear\WearSource::Bag);

            return true;
        }

        // Through the one writer. The API sends the dress slot (1..4); its pack type is 4..7. A pack of another type
        // is a 404, and taking off a pack that is not worn changes nothing.
        $wearType = \Modules\Mall\Services\Wear\WearService::SLOT_TO_TYPE[(int) $type] ?? null;
        if ($wearType === null || ($pack && (int) $pack->type !== $wearType)) {
            return false;
        }

        $wear = app(\Modules\Mall\Services\Wear\WearService::class);
        if ($pack) {
            $wear->unwear($user, $pack, \Modules\Mall\Services\Wear\WearSource::Bag);
        } elseif ($worn = $wear->worn($user, $wearType)) {
            $wear->unwear($user, $worn, \Modules\Mall\Services\Wear\WearSource::Bag);
        } else {
            $wear->refresh($user, $wearType);   // nothing worn: make the column say so
        }

        return true;
    }
}
