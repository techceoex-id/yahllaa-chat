<?php

declare(strict_types=1);

namespace Modules\EventWeeklyStar\Entities;

use App\Models\User;
use Illuminate\Database\Eloquent\Model;

class WeeklyStarAward extends Model
{
    protected $table = 'weekly_star_awards';

    protected $guarded = [];

    protected $casts = [
        'paid_at' => 'datetime',
    ];

    public function user()
    {
        return $this->belongsTo(User::class, 'user_id');
    }
}
