<?php

declare(strict_types=1);

namespace Modules\SpecialId\Entities;

use Illuminate\Database\Eloquent\Model;

/** SpecialIdCategory */
class SpecialIdCategory extends Model
{
    protected $table = 'special_id_categories';

    protected $guarded = [];

    protected $casts = [
        'created_at' => 'datetime',
        'updated_at' => 'datetime',
    ];
}
