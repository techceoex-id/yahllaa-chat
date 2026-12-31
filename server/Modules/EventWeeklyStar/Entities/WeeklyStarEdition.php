<?php

declare(strict_types=1);

namespace Modules\EventWeeklyStar\Entities;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

class WeeklyStarEdition extends Model
{
    protected $table = 'weekly_star_editions';

    protected $guarded = [];

    protected $casts = [
        'gift_ids' => 'array',
        'start_at' => 'datetime',
        'end_at' => 'datetime',
        'settled_at' => 'datetime',
    ];

    public function rankPrizes(): HasMany
    {
        return $this->hasMany(WeeklyStarRankPrize::class, 'edition_id')->orderBy('board')->orderBy('rank_from');
    }

    public function targetPrizes(): HasMany
    {
        return $this->hasMany(WeeklyStarTargetPrize::class, 'edition_id')->orderBy('board')->orderBy('target_value');
    }

    public function awards(): HasMany
    {
        return $this->hasMany(WeeklyStarAward::class, 'edition_id')->orderByDesc('id');
    }
}
