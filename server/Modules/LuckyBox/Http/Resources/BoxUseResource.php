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
        $myPick = null;
        $biggest = null;
        if ($use->relationLoaded('picks')) {
            $picksCount = $use->picks->count();
            if ($viewerId !== null) {
                $joined = $use->picks->contains(fn (BoxPick $p): bool => (int) $p->user_id === $viewerId);
                $mine = $use->picks->first(fn (BoxPick $p): bool => (int) $p->user_id === $viewerId);
                if ($mine) {
                    $myPick = ['coins' => (int) $mine->coins, 'is_winner' => (bool) $mine->is_winner, 'is_biggest' => (bool) $mine->is_biggest];
                }
            }
            $winnerPicks = $use->picks->filter(fn (BoxPick $p): bool => (bool) $p->is_winner && (int) $p->coins > 0);
            if ($winnerPicks->isNotEmpty()) {
                $top = $winnerPicks->sortByDesc('coins')->first();
                $biggest = ['user_id' => (int) $top->user_id, 'coins' => (int) $top->coins];
            }
        }

        $avatar = $owner ? Avatar::of($owner) : null;
        $claimAt = (int) ($use->start_at ?: $use->claim_at);
        $average = (int) $use->type === 0 && (int) $use->users_num > 0 ? intdiv((int) $use->coins, (int) $use->users_num) : 0;
        $minShare = $average > 0 ? max(1, (int) floor($average * 0.5)) : 0;
        $picks = [];
        if ($use->relationLoaded('picks')) {
            $picks = $use->picks->map(function (BoxPick $pick): array {
                $user = $pick->relationLoaded('user') ? $pick->user : null;
                $pickAvatar = $user ? Avatar::of($user) : null;

                return [
                    'id' => (int) $pick->id,
                    'user_id' => (int) $pick->user_id,
                    'name' => $user ? (string) $user->name : '',
                    'uid' => $user ? (string) ($user->uid ?? '') : '',
                    'image' => (string) ($pickAvatar ?? ''),
                    'image_url' => (string) (getImagePath($pickAvatar) ?? ''),
                    'coins' => (int) $pick->coins,
                    'is_winner' => (bool) $pick->is_winner,
                    'is_biggest' => (bool) $pick->is_biggest,
                ];
            })->values()->all();
        }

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
            'is_ready' => $now >= (int) $use->start_at,
            'claim_at' => $claimAt,
            'claim_window_seconds' => (int) \Modules\LuckyBox\Services\LuckyBoxService::CLAIM_WINDOW_SECONDS,
            'start_at' => (int) $use->start_at,
            'end_at' => (int) $use->end_at,
            'is_owner' => $viewerId !== null && (int) $use->user_id === $viewerId,
            'is_joined' => $joined,
            'is_followed' => isset(self::$followed[(int) $use->user_id]),
            'picks_count' => $picksCount,
            'picks' => $picks,
            'my_pick' => $myPick,
            'biggest' => $biggest,
            'share' => $average,
            'min_share' => $minShare,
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
