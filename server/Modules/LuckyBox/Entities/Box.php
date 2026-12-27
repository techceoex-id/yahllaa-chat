<?php

declare(strict_types=1);

namespace Modules\LuckyBox\Entities;

use Illuminate\Database\Eloquent\Model;

/** Satu jenis kotak (Normal atau Super): nama, koin, jumlah penangkap, gambar dan durasi. */
class Box extends Model
{
    protected $table = 'lucky_boxes';

    protected $guarded = ['id'];

    protected $casts = [
        'type' => 'integer',
        'coins' => 'integer',
        'users_num' => 'integer',
        'duration_hours' => 'integer',
        'enabled' => 'boolean',
        'sort' => 'integer',
    ];
}
