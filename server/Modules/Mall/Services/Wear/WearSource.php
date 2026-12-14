<?php

namespace Modules\Mall\Services\Wear;

/**
 * Who asked for a wear. Only recorded in the log line WearService writes; it never changes the rule (the newest wear
 * wins).
 */
enum WearSource: string
{
    case Bag = 'bag';
    case Purchase = 'purchase';
    case Gift = 'gift';
    case Dedicate = 'dedicate';
    case Vip = 'vip';
    case Reconcile = 'reconcile';
    case Admin = 'admin';   // a staff member's edit in the panel

    /** Only for the log line: the grant paths carry a free-text receive_type ('dash-dedicate', a vip grant...). */
    public static function fromReceiveType(?string $receiveType): self
    {
        $r = strtolower((string) $receiveType);

        return match (true) {
            str_starts_with($r, 'dash') => self::Dedicate,
            str_contains($r, 'vip') => self::Vip,
            default => self::Gift,
        };
    }
}
