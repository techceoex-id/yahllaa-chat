<?php

declare(strict_types=1);

namespace Modules\LuckyBox\Services;

use App\Helpers\Common;
use App\Services\SettingsService;

/** Semua pengaturan Lucky Box dari panel: durasi kotak Normal, persen biaya Super, dan tempat ikon. */
final class LuckyBoxSettings
{
    public const KEY_NORMAL_DURATION = 'lucky_box_normal_duration_hours';
    public const KEY_SUPER_PERCENT = 'lucky_box_super_percent';
    public const KEY_ICON_PLACE = 'lucky_box_icon_place';

    public const NORMAL_DURATION_DEFAULT = 24;
    public const NORMAL_DURATION_MIN = 1;
    public const NORMAL_DURATION_MAX = 168;

    public const SUPER_PERCENT_DEFAULT = 20;
    public const SUPER_PERCENT_MIN = 0;
    public const SUPER_PERCENT_MAX = 90;

    public const ICON_PLACE_DEFAULT = 'both';
    public const ICON_PLACES = ['arena', 'room', 'both'];

    public static function normalDurationHours(): int
    {
        $value = Common::getSettingValue(self::KEY_NORMAL_DURATION);
        if (! is_numeric($value)) {
            return self::NORMAL_DURATION_DEFAULT;
        }

        return max(self::NORMAL_DURATION_MIN, min(self::NORMAL_DURATION_MAX, (int) $value));
    }

    public static function superPercent(): int
    {
        $value = Common::getSettingValue(self::KEY_SUPER_PERCENT);
        if (! is_numeric($value)) {
            return self::SUPER_PERCENT_DEFAULT;
        }

        return max(self::SUPER_PERCENT_MIN, min(self::SUPER_PERCENT_MAX, (int) $value));
    }

    public static function iconPlace(): string
    {
        $value = (string) (Common::getSettingValue(self::KEY_ICON_PLACE) ?? self::ICON_PLACE_DEFAULT);

        return in_array($value, self::ICON_PLACES, true) ? $value : self::ICON_PLACE_DEFAULT;
    }

    /** @return array{normal_duration_hours: int, super_percent: int, icon_place: string} */
    public static function payload(): array
    {
        return [
            'normal_duration_hours' => self::normalDurationHours(),
            'super_percent' => self::superPercent(),
            'icon_place' => self::iconPlace(),
        ];
    }

    /** @param array<string,mixed> $data */
    public static function save(array $data): void
    {
        $settings = app(SettingsService::class);

        if (array_key_exists(self::KEY_NORMAL_DURATION, $data)) {
            $hours = (int) $data[self::KEY_NORMAL_DURATION];
            $hours = max(self::NORMAL_DURATION_MIN, min(self::NORMAL_DURATION_MAX, $hours));
            $settings->set(self::KEY_NORMAL_DURATION, (string) $hours);
        }

        if (array_key_exists(self::KEY_SUPER_PERCENT, $data)) {
            $percent = (int) $data[self::KEY_SUPER_PERCENT];
            $percent = max(self::SUPER_PERCENT_MIN, min(self::SUPER_PERCENT_MAX, $percent));
            $settings->set(self::KEY_SUPER_PERCENT, (string) $percent);
        }

        if (array_key_exists(self::KEY_ICON_PLACE, $data)) {
            $place = (string) $data[self::KEY_ICON_PLACE];
            if (in_array($place, self::ICON_PLACES, true)) {
                $settings->set(self::KEY_ICON_PLACE, $place);
            }
        }
    }
}
