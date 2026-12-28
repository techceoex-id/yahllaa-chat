<?php

declare(strict_types=1);

namespace Modules\FamilyCenter\Entities;

use App\Models\User;
use Illuminate\Database\Eloquent\Model;

class Family extends Model
{
    protected $table = 'families';

    protected $guarded = ['id'];

    protected $casts = [
        'owner_id' => 'integer',
        'experience' => 'integer',
        'level_id' => 'integer',
    ];

    public function owner()
    {
        return $this->belongsTo(User::class, 'owner_id');
    }

    public function level()
    {
        return $this->belongsTo(FamilyLevel::class, 'level_id');
    }

    public function members()
    {
        return $this->hasMany(FamilyMember::class, 'family_id');
    }

    public function joinRequests()
    {
        return $this->hasMany(FamilyJoinRequest::class, 'family_id');
    }

    public function reports()
    {
        return $this->hasMany(FamilyReport::class, 'family_id');
    }
}
