<?php

namespace Modules\Vip\Models;

use Illuminate\Database\Eloquent\Model;

class VipBagItem extends Model
{
    protected $table = 'f_vip__bag';
    protected $guarded = ['id'];
    protected $casts = ['switches' => 'array', 'expires_at' => 'datetime', 'activated_at' => 'datetime', 'is_worn' => 'bool', 'user_switch' => 'bool', 'can_buy' => 'bool', 'can_gift' => 'bool', 'is_open' => 'bool'];

    protected static function booted(): void
    {
        // the last VIP of a person is gone: the look, the badge, the title and the privileges go with it
        static::deleted(function (self $row): void {
            $uid = (int) $row->user_id;
            if ($uid <= 0) return;
            if (static::where('user_id', $uid)->exists()) return;
            \Modules\Vip\Services\VipService::strip($uid);
        });
    }
}
