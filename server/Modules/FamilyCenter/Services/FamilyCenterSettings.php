<?php

declare(strict_types=1);

namespace Modules\FamilyCenter\Services;

use App\Helpers\Common;
use App\Services\SettingsService;

final class FamilyCenterSettings
{
    public const KEY_PRICE = 'family_price';
    public const PRICE_DEFAULT = 10000;
    public const PRICE_MAX = 1000000000;

    public static function creationPrice(): int
    {
        $value = Common::getSettingValue(self::KEY_PRICE);
        if (! is_numeric($value)) {
            return self::PRICE_DEFAULT;
        }

        return max(0, min(self::PRICE_MAX, (int) $value));
    }

    /** @return array{family_price: int} */
    public static function payload(): array
    {
        return ['family_price' => self::creationPrice()];
    }

    /** @param array<string,mixed> $data */
    public static function save(array $data): void
    {
        if (! array_key_exists(self::KEY_PRICE, $data)) {
            return;
        }
        $price = max(0, min(self::PRICE_MAX, (int) $data[self::KEY_PRICE]));
        app(SettingsService::class)->set(self::KEY_PRICE, (string) $price);
    }
}
