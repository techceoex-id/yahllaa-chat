<?php

declare(strict_types=1);

namespace Modules\Mall\Support\Packs;

use App\Models\User;

/**
 * PORT PackGrant: how the base gives a user an item or a VIP level (the admin tools, the event and reward
 * distributors, the shop's gift paths) without naming the store or the VIP. The store binds the real grant; without
 * it {@see NullPackGrant} writes nothing.
 * An `expire` of 0 or absent on a ware with no duration of its own gets the product default and logs a warning.
 * `$vip` / `$ware` are the feature's own models (OVip / Ware); the base never types them.
 */
interface PackGrant
{

    /** Deletes the packs `$receiveType` gave for target `$id` of ware type `$type`. */
    public function removeEventsWareFromUser(User $user, $id, $receiveType, $type);

    /** @return mixed the pack, or false when skipped */
    public function addWareToUser(User $user, object $ware, $expire, $sender = null, $receiveType = null, $sendNotification = 1, array $packAttributes = []);

    /** @return mixed the pack, or false when skipped */
    public function addEvintsWareToUser(User $user, object $ware, $expir, $sender = null, $receiveType = null, $isUsed = null, $feature = null, $message = null);

}
