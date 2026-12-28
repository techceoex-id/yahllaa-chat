<?php

declare(strict_types=1);

namespace Modules\FamilyCenter\Entities;

use Illuminate\Database\Eloquent\Model;

class FamilyLevel extends Model
{
    protected $table = 'family_levels';

    protected $guarded = ['id'];

    protected $casts = [
        'experience_required' => 'integer',
        'max_members' => 'integer',
        'max_admins' => 'integer',
        'sort' => 'integer',
    ];
}
