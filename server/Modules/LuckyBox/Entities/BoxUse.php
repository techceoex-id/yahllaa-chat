<?php

declare(strict_types=1);

namespace Modules\LuckyBox\Entities;

use App\Models\User;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

/** Satu kotak yang sudah dilempar: koinnya, penangkaphya, sisa waktu dan daftar penangkapnya. */
class BoxUse extends Model
{
    protected $table = 'box_uses';

    protected $guarded = ['id'];

    protected $casts = [
        'box_id' => 'integer',
        'user_id' => 'integer',
        'venue_id' => 'integer',
        'from_venue_id' => 'integer',
        'type' => 'integer',
        'coins' => 'integer',
        'users_num' => 'integer',
        'used_num' => 'integer',
        'not_used_num' => 'integer',
        'used_coins' => 'integer',
        'unused_coins' => 'integer',
        'shares' => 'array',
        'is_closed' => 'boolean',
        'start_at' => 'integer',
        'end_at' => 'integer',
        'claim_at' => 'integer',
    ];

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class, 'user_id');
    }

    public function box(): BelongsTo
    {
        return $this->belongsTo(Box::class, 'box_id');
    }

    public function picks(): HasMany
    {
        return $this->hasMany(BoxPick::class, 'box_use_id');
    }
}
