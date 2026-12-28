<?php

declare(strict_types=1);

namespace Modules\FamilyCenter\Entities;

use App\Models\User;
use Illuminate\Database\Eloquent\Model;

class FamilyReport extends Model
{
    protected $table = 'family_reports';

    protected $guarded = ['id'];

    protected $casts = [
        'family_id' => 'integer',
        'user_id' => 'integer',
    ];

    public function family()
    {
        return $this->belongsTo(Family::class, 'family_id');
    }

    public function user()
    {
        return $this->belongsTo(User::class, 'user_id');
    }
}
