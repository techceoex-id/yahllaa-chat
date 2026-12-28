<?php

declare(strict_types=1);

namespace Modules\FamilyCenter\Entities;

use App\Models\User;
use Illuminate\Database\Eloquent\Model;

class FamilyMember extends Model
{
    public const ROLE_OWNER = 1;
    public const ROLE_ADMIN = 2;
    public const ROLE_MEMBER = 3;

    protected $table = 'family_members';

    protected $guarded = ['id'];

    protected $casts = [
        'family_id' => 'integer',
        'user_id' => 'integer',
        'role' => 'integer',
        'joined_at' => 'datetime',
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
