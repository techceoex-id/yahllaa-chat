<?php

declare(strict_types=1);

namespace Modules\LuckyBox\Services;

use App\Helpers\Common;
use App\Services\SettingsService;

/** Semua pengaturan Lucky Box dari panel: durasi kotak Normal, persen biaya Super, tempat ikon, dan developer settings banner terbang. */
final class LuckyBoxSettings
{
    public const KEY_NORMAL_DURATION = 'lucky_box_normal_duration_hours';
    public const KEY_SUPER_PERCENT = 'lucky_box_super_percent';
    public const KEY_ICON_PLACE = 'lucky_box_icon_place';

    public const KEY_BANNER_ENABLED = 'lucky_box_banner_enabled';
    public const KEY_BANNER_ENTER_MS = 'lucky_box_banner_enter_ms';
    public const KEY_BANNER_HOLD_MS = 'lucky_box_banner_hold_ms';
    public const KEY_BANNER_EXIT_MS = 'lucky_box_banner_exit_ms';
    public const KEY_BANNER_SVGA = 'lucky_box_banner_svga';
    public const KEY_BANNER_EXTRA = 'lucky_box_banner_extra';

    public const NORMAL_DURATION_DEFAULT = 24;
    public const NORMAL_DURATION_MIN = 1;
    public const NORMAL_DURATION_MAX = 168;

    public const SUPER_PERCENT_DEFAULT = 20;
    public const SUPER_PERCENT_MIN = 0;
    public const SUPER_PERCENT_MAX = 90;

    public const ICON_PLACE_DEFAULT = 'both';
    public const ICON_PLACES = ['arena', 'room', 'both'];

    public const BANNER_ENABLED_DEFAULT = 1;
    public const BANNER_ENTER_DEFAULT = 1200;
    public const BANNER_ENTER_MIN = 200;
    public const BANNER_ENTER_MAX = 5000;
    public const BANNER_HOLD_DEFAULT = 3000;
    public const BANNER_HOLD_MIN = 0;
    public const BANNER_HOLD_MAX = 15000;
    public const BANNER_EXIT_DEFAULT = 1200;
    public const BANNER_EXIT_MIN = 200;
    public const BANNER_EXIT_MAX = 5000;

    public static function normalDurationHours(): int
    {
        return self::intSetting(self::KEY_NORMAL_DURATION, self::NORMAL_DURATION_DEFAULT, self::NORMAL_DURATION_MIN, self::NORMAL_DURATION_MAX);
    }

    public static function superPercent(): int
    {
        return self::intSetting(self::KEY_SUPER_PERCENT, self::SUPER_PERCENT_DEFAULT, self::SUPER_PERCENT_MIN, self::SUPER_PERCENT_MAX);
    }

    public static function iconPlace(): string
    {
        $value = (string) (Common::getSettingValue(self::KEY_ICON_PLACE) ?? self::ICON_PLACE_DEFAULT);

        return in_array($value, self::ICON_PLACES, true) ? $value : self::ICON_PLACE_DEFAULT;
    }

    public static function bannerEnabled(): bool
    {
        $value = Common::getSettingValue(self::KEY_BANNER_ENABLED);
        if ($value === null || $value === '') {
            return self::BANNER_ENABLED_DEFAULT === 1;
        }

        return (int) $value === 1;
    }

    public static function bannerEnterMs(): int
    {
        return self::intSetting(self::KEY_BANNER_ENTER_MS, self::BANNER_ENTER_DEFAULT, self::BANNER_ENTER_MIN, self::BANNER_ENTER_MAX);
    }

    public static function bannerHoldMs(): int
    {
        return self::intSetting(self::KEY_BANNER_HOLD_MS, self::BANNER_HOLD_DEFAULT, self::BANNER_HOLD_MIN, self::BANNER_HOLD_MAX);
    }

    public static function bannerExitMs(): int
    {
        return self::intSetting(self::KEY_BANNER_EXIT_MS, self::BANNER_EXIT_DEFAULT, self::BANNER_EXIT_MIN, self::BANNER_EXIT_MAX);
    }

    /** Path file SVGA banner yang diunggah dari panel; kosong berarti banner bawaan aplikasi dipakai. */
    public static function bannerSvga(): string
    {
        $value = Common::getSettingValue(self::KEY_BANNER_SVGA);

        return is_string($value) ? trim($value) : '';
    }

    public static function bannerSvgaUrl(): string
    {
        $path = self::bannerSvga();

        return $path === '' ? '' : (string) getImagePath($path);
    }

    /** Extra data JSON bebas untuk developer (disimpan sebagai JSON object). */
    public static function bannerExtraRaw(): string
    {
        $value = Common::getSettingValue(self::KEY_BANNER_EXTRA);
        if (! is_string($value) || trim($value) === '') {
            return '{}';
        }
        $decoded = json_decode($value, true);
        if (! is_array($decoded)) {
            return '{}';
        }

        return (string) json_encode((object) $decoded, JSON_UNESCAPED_UNICODE);
    }

    /** @return array<string,mixed> */
    public static function bannerExtra(): array
    {
        $decoded = json_decode(self::bannerExtraRaw(), true);

        return is_array($decoded) ? $decoded : [];
    }

    /** @return array{normal_duration_hours: int, super_percent: int, icon_place: string, banner_enabled: int, banner_enter_ms: int, banner_hold_ms: int, banner_exit_ms: int, banner_svga: string, banner_svga_url: string, banner_extra: string} */
    public static function payload(): array
    {
        return [
            'normal_duration_hours' => self::normalDurationHours(),
            'super_percent' => self::superPercent(),
            'icon_place' => self::iconPlace(),
            'banner_enabled' => self::bannerEnabled() ? 1 : 0,
            'banner_enter_ms' => self::bannerEnterMs(),
            'banner_hold_ms' => self::bannerHoldMs(),
            'banner_exit_ms' => self::bannerExitMs(),
            'banner_svga' => self::bannerSvga(),
            'banner_svga_url' => self::bannerSvgaUrl(),
            'banner_extra' => self::bannerExtraRaw(),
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

        if (array_key_exists(self::KEY_BANNER_ENABLED, $data)) {
            $settings->set(self::KEY_BANNER_ENABLED, (int) $data[self::KEY_BANNER_ENABLED] === 1 ? '1' : '0');
        }

        if (array_key_exists(self::KEY_BANNER_ENTER_MS, $data)) {
            $value = (int) $data[self::KEY_BANNER_ENTER_MS];
            $value = max(self::BANNER_ENTER_MIN, min(self::BANNER_ENTER_MAX, $value));
            $settings->set(self::KEY_BANNER_ENTER_MS, (string) $value);
        }

        if (array_key_exists(self::KEY_BANNER_HOLD_MS, $data)) {
            $value = (int) $data[self::KEY_BANNER_HOLD_MS];
            $value = max(self::BANNER_HOLD_MIN, min(self::BANNER_HOLD_MAX, $value));
            $settings->set(self::KEY_BANNER_HOLD_MS, (string) $value);
        }

        if (array_key_exists(self::KEY_BANNER_EXIT_MS, $data)) {
            $value = (int) $data[self::KEY_BANNER_EXIT_MS];
            $value = max(self::BANNER_EXIT_MIN, min(self::BANNER_EXIT_MAX, $value));
            $settings->set(self::KEY_BANNER_EXIT_MS, (string) $value);
        }

        if (array_key_exists(self::KEY_BANNER_EXTRA, $data)) {
            $raw = trim((string) ($data[self::KEY_BANNER_EXTRA] ?? ''));
            $decoded = $raw === '' ? [] : json_decode($raw, true);
            if (is_array($decoded)) {
                $settings->set(self::KEY_BANNER_EXTRA, (string) json_encode((object) $decoded, JSON_UNESCAPED_UNICODE));
            }
        }
    }

    private static function intSetting(string $key, int $default, int $min, int $max): int
    {
        $value = Common::getSettingValue($key);
        if (! is_numeric($value)) {
            return $default;
        }

        return max($min, min($max, (int) $value));
    }
}
