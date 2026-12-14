<?php

declare(strict_types=1);

namespace Modules\SpecialId\Support;

/** Efek teks yang bisa dipakai ID khusus. Warnanya 1 sampai 4, dan app menjalankan gradasinya kalau lebih dari satu. */
final class Effects
{
    public const ALL = [
        'static' => 'Static',
        'glow' => 'Glow',
        'flow_gradient' => 'Flow Gradient',
        'pulse' => 'Pulse',
        'shimmer' => 'Shimmer',
        'neon' => 'Neon',
        'sparkle' => 'Sparkle',
        'wave' => 'Wave',
        'shine' => 'Kilau (mengkilap)',
    ];

    /** @return array<string,string> */
    public static function options(): array
    {
        return self::ALL;
    }

    public static function valid(?string $effect): string
    {
        $effect = (string) $effect;

        return isset(self::ALL[$effect]) ? $effect : 'static';
    }
}
