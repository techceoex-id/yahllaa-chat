<?php

declare(strict_types=1);

namespace Modules\FamilyCenter\Entities;

use App\Models\User;
use Illuminate\Database\Eloquent\Model;

class FamilyJoinRequest extends Model
{
    public const STATUS_PENDING = 0;
    public const STATUS_ACCEPTED = 1;
    public const STATUS_REJECTED = 2;

    protected $table = 'family_join_requests';

    protected $guarded = ['id'];

    protected $casts = [
        'family_id' => 'integer',
        'user_id' => 'integer',
        'status' => 'integer',
        'handled_by' => 'integer',
        'handled_at' => 'datetime',
    ];

    public function family()
    {
        return $this->belongsTo(Family::class, 'family_id');
    }

    public function user()
    {
        return $this->belongsTo(User::class, 'user_id');
    }
}
