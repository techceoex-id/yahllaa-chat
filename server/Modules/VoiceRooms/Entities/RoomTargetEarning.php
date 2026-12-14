<?php

namespace Modules\VoiceRooms\Entities;

use Illuminate\Database\Eloquent\Model;

/**
 * A room's unpaid salary rows (table room_target_earnings).
 *
 * The RoomTarget module that used to own this model is not installed on this server, so VoiceRooms carries its own
 * mapping of the same table. Kept plain on purpose: the room salary code only reads room_id, is_paid, earning_usd
 * and cut_amount.
 */
class RoomTargetEarning extends Model
{
    protected $table = 'room_target_earnings';

    protected $guarded = [];

    protected $casts = [
        'room_id' => 'integer',
        'is_paid' => 'integer',
        'cut_amount' => 'integer',
        'earning_usd' => 'float',
    ];
}
