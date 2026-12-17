<?php

declare(strict_types=1);

namespace Modules\VoiceRooms\Gifts\Lucky;

use App\Support\FeatureCalls;
use Modules\VoiceRooms\Gifts\Support\GiftRooms;
use Modules\VoiceRooms\Gifts\Support\RoomGiftContext;

/**
 * What the voice rooms tell the lucky gifts about themselves: the places a lucky gift can be sent at (an audio room, a live), the word an
 * old client used to say which of the two, the shape of a payload queued before places had kinds, and the names the lucky report shows.
 * Each is a feature call the lucky gifts read when they need it, so no provider order matters and a base without the rooms asks nobody.
 */
final class RoomLuckyRegistration
{
    public static function register(): void
    {
        // the table the sender names is the table the room is looked up in
        FeatureCalls::register('lucky_place.' . RoomGiftContext::KIND_AUDIO, 'rooms', static fn (): RoomLuckyPlace => new RoomLuckyPlace(GiftRooms::KIND_ROOM));
        FeatureCalls::register('lucky_place.' . RoomGiftContext::KIND_LIVE, 'rooms', static fn (): RoomLuckyPlace => new RoomLuckyPlace(GiftRooms::KIND_LIVE));

        // The lucky cashback asks the place to tell everybody in it about a finished round (`lucky_cashback.announce.<kind>`, with the
        // place id and the round payload the sender's own phone got as its reply). Without this answer only the sender's phone draws.
        foreach ([RoomGiftContext::KIND_AUDIO, RoomGiftContext::KIND_LIVE] as $kind) {
            FeatureCalls::register('lucky_cashback.announce.' . $kind, 'rooms', static function (int $roomId, array $payload): void {
                self::announceCashbackRound($roomId, $payload);
            });
        }

        // an old client says `target`: 'stream' for a live, anything else (or nothing) for a room
        FeatureCalls::register('lucky_place.legacy_targets', 'rooms', static fn (): array => [
            'stream' => RoomGiftContext::KIND_LIVE,
            '*' => RoomGiftContext::KIND_AUDIO,
        ]);

        FeatureCalls::register('lucky_place.legacy_payload', 'rooms', static fn (array $old): array => self::placeOfAnOldPayload($old));

        FeatureCalls::register('lucky_report.place_cells', 'rooms', static function (array $ids): array {
            $cells = [];
            foreach (app(GiftRooms::class)->names($ids) as $id => $name) {
                $cells[$id] = ['label' => $name, 'url' => admin_url('rooms/' . $id)];
            }

            return $cells;
        });
        // the report lets the admin type either a room id or its owner's id
        FeatureCalls::register('lucky_report.place_id', 'rooms', static fn (int $number): ?int => app(GiftRooms::class)->resolveId($number));
    }

    /**
     * Tells every member of the room about a finished cashback round, as the wire frame `lucky_cashback_round` whose `round` is the
     * payload itself. The app draws the sender's ball, banner and strip from it. A failure here is logged by the caller and never
     * fails the paid send.
     *
     * @param  array<string, mixed>  $payload
     */
    public static function announceCashbackRound(int $roomId, array $payload): void
    {
        $senderId = (int) ($payload['sender']['id'] ?? 0);
        // The round fields sit at the top level as well: the app reads round_id straight off the frame and draws nothing
        // when it only finds the nested copy.
        $content = ['message' => 'lucky_cashback_round', 'senderId' => (string) $senderId] + $payload;
        $content['round'] = $payload;
        // The app drops a realtime frame whose place_id equals the room the viewer is standing in (it expects an
        // in-session copy, which the cashback round never had), so the announced copy names the place differently.
        $content['place_id'] = 'announce-' . $roomId;

        \Modules\VoiceRooms\Support\RoomData::sendToStream(
            'SendCustomCommand',
            $roomId,
            $senderId,
            json_encode(['messageContent' => $content], JSON_UNESCAPED_UNICODE)
        );
    }

    /**
     * A payload queued before places had kinds (room_id, room_type, room_kind, room_session, charizma_status, last_pk, pk_battle_*) in the
     * shape the lucky gifts read now. The room's `room_kind` is the table it was found in; `room_type` decides the kind it is booked under.
     *
     * @param  array<string, mixed>  $old
     * @return array<string, mixed>
     */
    public static function placeOfAnOldPayload(array $old): array
    {
        if (! isset($old['room_id'])) {
            return $old;
        }
        $snapshot = [
            'table' => $old['room_kind'] ?? GiftRooms::KIND_ROOM,
            'type' => $old['room_type'] ?? null,
            'charisma' => $old['charizma_status'] ?? false,
            'last_pk' => $old['last_pk'] ?? false,
        ];
        if (array_key_exists('pk_battle_id', $old)) {
            $snapshot['pk_battle_id'] = $old['pk_battle_id'];
            $snapshot['pk_battle_evidence'] = $old['pk_battle_evidence'] ?? (($old['pk_battle_id'] ?? null) !== null);
        }

        return $old + [
            'place' => ($old['room_type'] ?? 'audio') === 'audio' ? RoomGiftContext::KIND_AUDIO : RoomGiftContext::KIND_LIVE,
            'place_id' => $old['room_id'],
            'place_session' => $old['room_session'] ?? 0,
            'place_snapshot' => $snapshot,
        ];
    }
}
