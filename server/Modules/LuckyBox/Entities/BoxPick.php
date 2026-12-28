<?php

declare(strict_types=1);

namespace Modules\LuckyBox\Entities;

use App\Models\User;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/** Satu penangkap: user yang mengambil kotak Normal atau ikut daftar kotak Super. */
class BoxPick extends Model
{
    protected $table = 'box_picks';

    protected $guarded = ['id'];

    protected $casts = [
        'box_use_id' => 'integer',
        'user_id' => 'integer',
        'coins' => 'integer',
        'is_winner' => 'boolean',
        'is_biggest' => 'boolean',
    ];

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class, 'user_id');
    }

    public function boxUse(): BelongsTo
    {
        return $this->belongsTo(BoxUse::class, 'box_use_id');
    }
}
