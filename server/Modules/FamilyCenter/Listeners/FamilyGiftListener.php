<?php

declare(strict_types=1);

namespace Modules\FamilyCenter\Listeners;

use Modules\FamilyCenter\Services\FamilyCenterService;
use Modules\Gifts\Events\GiftSent;

class FamilyGiftListener
{
    public function handle(GiftSent $event): void
    {
        try {
            FamilyCenterService::addGiftExperience($event->receiverIds, $event->total);
        } catch (\Throwable $e) {
            report($e);
        }
    }
}
