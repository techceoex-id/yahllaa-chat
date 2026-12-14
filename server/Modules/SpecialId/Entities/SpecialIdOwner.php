<?php

declare(strict_types=1);

namespace Modules\SpecialId\Entities;

use Illuminate\Database\Eloquent\Model;

/** SpecialIdOwner */
class SpecialIdOwner extends Model
{
    protected $table = 'special_id_owners';

    protected $guarded = [];

    protected $casts = [
        'created_at' => 'datetime',
        'updated_at' => 'datetime',
    ];
}
