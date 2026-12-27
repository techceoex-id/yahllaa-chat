<?php

declare(strict_types=1);

namespace Modules\LuckyBox\Entities;

use Illuminate\Database\Eloquent\Model;

/** Satu pilihan jumlah penangkap untuk satu jenis kotak (baris "Users" di panel). */
class BoxQuantity extends Model
{
    protected $table = 'lucky_box_quantities';

    protected $guarded = ['id'];

    protected $casts = [
        'box_id' => 'integer',
        'users_num' => 'integer',
    ];
}
