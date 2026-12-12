<?php

namespace Modules\Vip\Support;

use App\Support\FeatureCalls;
use Illuminate\Support\Facades\DB;
use Modules\Vip\Models\VipLevel;

/**
 * The VIP badge as a real badge of the Badges (medal) module: the picture uploaded on the VIP level becomes one badge
 * row (VIP 1 ... VIP 7), and every VIP bought, gifted or given by an admin also gives that badge for the same days.
 * Then it is the medal module that draws it beside the name and lets the user wear or hide it; with that module off
 * nothing here runs and the VIP still works.
 */
final class VipBadges
{
    public static function available(): bool
    {
        return FeatureCalls::has('badges.award');
    }

    /** The badge row of a VIP level, made or refreshed from the picture uploaded in VIP Levels; null when the level has no picture. */
    public static function rowForLevel(int $level): ?object
    {
        $lv = VipLevel::where('level', $level)->first();
        $image = trim((string) ($lv->badge_url ?? ''));
        if (! $lv || $image === '') {
            return null;
        }

        $name = 'VIP ' . $level;
        $type = self::type($image);
        $aspect = self::aspect($image);
        $row = DB::table('badges')->where('name', $name)->first();

        if ($row === null) {
            DB::table('badges')->insert([
                'name' => $name, 'priority' => 100 + $level, 'image' => $image, 'image_type' => $type, 'aspect' => $aspect,
                'default_days' => 0, 'price' => 0, 'for_sale' => 0, 'prize_source' => 'VIP',
                'created_at' => now(), 'updated_at' => now(),
            ]);
        } elseif ((string) $row->image !== $image) {
            DB::table('badges')->where('id', $row->id)->update([
                'image' => $image, 'image_type' => $type, 'aspect' => $aspect, 'updated_at' => now(),
            ]);
        }

        return DB::table('badges')->where('name', $name)->first();
    }

    /** Gives the level's badge for the same days as the VIP; a badge already held is extended, never doubled. */
    public static function grant(int $userId, int $level, int $days): void
    {
        if ($userId <= 0 || ! self::available()) {
            return;
        }
        $row = self::rowForLevel($level);
        if ($row === null) {
            return;
        }
        try {
            \Modules\Badges\Support\Badges::award($userId, (int) $row->id, $days > 0 ? $days : null, 'vip');
            // a VIP holds one VIP badge: the one of the level they are on now. The badge of an older level is taken back, so
            // the name never keeps showing VIP 1 after the user moved up to VIP 7 (the medal module would draw both).
            DB::table('badge_users')->where('user_id', $userId)->where('source', 'vip')
                ->where('badge_id', '!=', (int) $row->id)->delete();
        } catch (\Throwable $e) {
            report($e);
        }
    }

    private static function type(string $image): string
    {
        return match (strtolower(pathinfo($image, PATHINFO_EXTENSION))) {
            'svga' => 'svga', 'vap' => 'vap', 'webp' => 'webp', 'mp4' => 'alpha', default => 'image',
        };
    }

    /** Width / height of the uploaded picture, so the badge keeps its shape beside the name. */
    private static function aspect(string $image): float
    {
        $rel = ltrim($image, '/');
        foreach ([public_path('storage/' . $rel), storage_path('app/public/' . $rel), public_path($rel)] as $file) {
            if (is_file($file)) {
                $size = @getimagesize($file);
                if ($size && (int) $size[1] > 0) {
                    return round((float) $size[0] / (float) $size[1], 3);
                }
            }
        }

        return 1.0;
    }
}
