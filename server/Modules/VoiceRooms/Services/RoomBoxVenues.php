<?php

declare(strict_types=1);

namespace Modules\VoiceRooms\Services;

use Modules\VoiceRooms\Support\PublicRoomAnnouncement;
use App\Support\FeatureCalls;
use Modules\VoiceRooms\Support\Rooms\RoomPresence;
use Modules\VoiceRooms\Support\Rooms\RoomStage;

/**
 * The voice rooms answer the lucky box's box_venue.* calls: a room is a place a box can be thrown into. The box page of the lucky box
 * needs none of this (a box with no place is for everybody); with these answers installed, POST box/send takes venue_id (a room id), GET box/open takes ?venue_id= and
 * the box is picked only by the people inside that room. Registered by the rooms' provider only while the lucky box is installed.
 */
final class RoomBoxVenues
{
    public static function register(): void
    {
        FeatureCalls::register('box_venue.find', 'rooms', fn (?string $uid, int|string|null $id) => app(RoomStage::class)->findRoom($uid, $id));
        FeatureCalls::register('box_venue.members', 'rooms', function (int $venueId): array {
            $presence = app(RoomPresence::class);
            $ids = $presence->userIdsIn($venueId);
            $ownerId = $presence->ownerIdOf($venueId);
            if ($ownerId !== null && $ownerId > 0) {
                $ids[] = $ownerId;
            }

            return array_values(array_unique(array_map('intval', $ids)));
        });
        FeatureCalls::register('box_venue.card', 'rooms', fn (int $venueId): array => app(RoomStage::class)->bannerCard($venueId));
        FeatureCalls::register('box_venue.frame', 'rooms', function (int $venueId, int $userId, string $frame): void {
            app(RoomStage::class)->sendFrame($venueId, $userId, $frame);
        });
        FeatureCalls::register('box_venue.cards', 'rooms', fn (array $venueIds): array => app(RoomStage::class)->roomCards($venueIds));
        // open to everybody: no password and an owner who does not hide it (the super-box banner of the whole app is sent for these only)
        FeatureCalls::register('box_venue.is_public', 'rooms', function (int $venueId): bool {
            $room = \Modules\VoiceRooms\Entities\Room::with('owner')->find($venueId);

            return PublicRoomAnnouncement::allowsRoom($room);
        });
        // semua room publik (tanpa password dan tidak disembunyikan pemiliknya): tujuan banner Super Box / kotak global
        FeatureCalls::register('box_venue.public_ids', 'rooms', function (): array {
            $rooms = \Modules\VoiceRooms\Entities\Room::query()
                ->with('owner')
                ->where(fn ($q) => $q->whereNull('room_pass')->orWhere('room_pass', ''))
                ->orderByDesc('id')
                ->limit(500)
                ->get(['id', 'room_pass', 'uid']);

            return $rooms->filter(fn ($room): bool => PublicRoomAnnouncement::allowsRoom($room))
                ->pluck('id')
                ->map(fn ($id): int => (int) $id)
                ->values()
                ->all();
        });
        FeatureCalls::register('box_venue.owned_in', 'rooms', fn (array $countryIds) => app(RoomStage::class)->roomIdsOwnedIn($countryIds));
    }
}
