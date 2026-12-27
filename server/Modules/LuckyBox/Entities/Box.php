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
        'duration_minutes' => 'integer',
        'enabled' => 'boolean',
        'sort' => 'integer',
    ];

    public function quantities()
    {
        return $this->hasMany(BoxQuantity::class, 'box_id')->orderBy('id');
    }

    public function getDurationMinutesValueAttribute(): int
    {
        return (int) ($this->duration_minutes ?: ((int) $this->duration_hours * 60));
    }

    public function getDurationMinutesTextAttribute(): string
    {
        return $this->duration_minutes_value . ' ' . __('luckybox::feature.minutes_short');
    }

    public function getQuantitiesTextAttribute(): string
    {
        return $this->quantities->pluck('users_num')->implode(', ');
    }
}
