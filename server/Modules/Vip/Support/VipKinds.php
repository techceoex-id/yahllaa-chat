<?php

namespace Modules\Vip\Support;

/** Privilege kinds. 18, 20 and 29 are already asked by the base; the rest by VIP and other features. */
final class VipKinds
{
    public const NAME_COLOR = 18;
    public const HIDE_LAST_SEEN = 20;
    public const HIDE_READ_RECEIPTS = 29;
    public const HIDE_VISITS = 13;
    public const HIDE_COUNTRY = 19;
    public const GIF_AVATAR = 22;
    public const KICK_PROTECTED = 9;
    public const BAN_PROTECTED = 15;
    public const HIDDEN_ROOM = 16;
    public const ANONYMOUS_ENTRY = 17;
    public const HIDE_RANKING = 30;

    public const NAMES = [
        13 => 'hide_visits', 19 => 'hide_country', 9 => 'kick_protected', 15 => 'ban_protected',
        16 => 'hidden_room', 17 => 'anonymous_entry', 22 => 'gif_avatar', 18 => 'name_color',
        20 => 'hide_last_seen', 29 => 'hide_read_receipts', 30 => 'hide_ranking',
    ];

    public static function of(int|string $kind): int
    {
        if (is_numeric($kind)) return (int) $kind;
        $flip = array_flip(self::NAMES);

        return (int) ($flip[$kind] ?? 0);
    }
}
