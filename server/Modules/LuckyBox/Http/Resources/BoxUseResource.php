<?php

declare(strict_types=1);

namespace Modules\LuckyBox\Http\Resources;

use App\Support\Avatar;
use Illuminate\Http\Resources\Json\JsonResource;
use Illuminate\Support\Facades\Auth;
use Modules\LuckyBox\Entities\BoxPick;
use Modules\LuckyBox\Entities\BoxUse;

/**
 * Bentuk payload satu kotak (box_uses) untuk API aplikasi, frame room, dan tab "Boxes" di profil room panel.
 *
 * @mixin BoxUse
 */
class BoxUseResource extends JsonResource
{
    /** @var array<int, true> user id yang diikuti penonton (diisi VoiceRooms sebelum collection) */
    private static array $followed = [];

    public static function initializeFollowMap(?int $viewerId, array $followedIds): void
    {
        self::$followed = array_fill_keys(array_map('intval', $followedIds), true);
    }

    public static function payload(BoxUse $use, ?int $viewerId): array
    {
        $owner = $use->relationLoaded('user') ? $use->user : null;
        $box = $use->relationLoaded('box') ? $use->box : null;
        $now = now()->timestamp;

        $joined = false;
        $picksCount = null;
        if ($use->relationLoaded('picks')) {
            $picksCount = $use->picks->count();
            if ($viewerId !== null) {
                $joined = $use->picks->contains(fn (BoxPick $p): bool => (int) $p->user_id === $viewerId);
            }
        }

        $avatar = $owner ? Avatar::of($owner) : null;

        return [
            'id' => (int) $use->id,
            'type' => (int) $use->type,
            'box_id' => (int) $use->box_id,
            'venue_id' => $use->venue_id === null ? null : (int) $use->venue_id,
            'from_venue_id' => $use->from_venue_id === null ? null : (int) $use->from_venue_id,
            'coins' => (int) $use->coins,
            'users_num' => (int) $use->users_num,
            'used_num' => (int) $use->used_num,
            'not_used_num' => (int) $use->not_used_num,
            'used_coins' => (int) $use->used_coins,
            'unused_coins' => (int) $use->unused_coins,
            'is_closed' => (bool) $use->is_closed,
            'is_expired' => (int) $use->end_at < $now,
            'start_at' => (int) $use->start_at,
            'end_at' => (int) $use->end_at,
            'is_owner' => $viewerId !== null && (int) $use->user_id === $viewerId,
            'is_joined' => $joined,
            'is_followed' => isset(self::$followed[(int) $use->user_id]),
            'picks_count' => $picksCount,
            'share' => (int) $use->type === 0 && (int) $use->users_num > 0 ? intdiv((int) $use->coins, (int) $use->users_num) : 0,
            'sender' => $owner ? [
                'id' => (int) $owner->id,
                'name' => (string) $owner->name,
                'uid' => (string) ($owner->uid ?? ''),
                'image' => (string) ($avatar ?? ''),
                'image_url' => (string) (getImagePath($avatar) ?? ''),
            ] : null,
            'box' => [
                'id' => $box ? (int) $box->id : (int) $use->box_id,
                'name' => $box ? (string) $box->name : '',
                'image' => $box ? (string) ($box->image ?? '') : '',
                'image_url' => $box && $box->image ? (string) getImagePath((string) $box->image) : '',
                'type' => (int) $use->type,
                'coins' => $box ? (int) $box->coins : (int) $use->coins,
            ],
        ];
    }

    /** @return array<string,mixed> */
    public function toArray($request): array
    {
        $viewerId = Auth::id() !== null ? (int) Auth::id() : null;

        return self::payload($this->resource, $viewerId);
    }
}
