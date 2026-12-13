<?php

namespace App\Http\Controllers\Api;

use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * What the AI assistant is allowed to know about this app: the real prices and the real features,
 * read from the panel the admins fill, so an answer never disagrees with what the app shows.
 */
class AiContextController
{
    public function index()
    {
        return response()->json(Cache::remember('ai_context:v1', 300, fn () => $this->build()));
    }

    protected function build(): array
    {
        $out = [
            'packages' => [],
            'channels' => [],
            'qris' => ['qris_active' => '0'],
            'vip' => [],
            'modules' => [],
        ];

        // VIP: the level, the price in coins, the length and the privileges the level carries
        if (Schema::hasTable('f_vip__levels')) {
            $privileges = [];
            if (Schema::hasTable('f_vip__privileges')) {
                foreach (DB::table('f_vip__privileges')->orderBy('kind')->get(['level', 'name']) as $p) {
                    $privileges[(int) $p->level][] = (string) $p->name;
                }
            }

            foreach (DB::table('f_vip__levels')->orderBy('level')->get() as $l) {
                $out['vip'][] = [
                    'level' => (int) $l->level,
                    'name' => (string) $l->name,
                    'price_coins' => (int) $l->price_coins,
                    'days' => (int) $l->days,
                    'is_open' => (bool) $l->is_open,
                    'can_buy' => (bool) $l->can_buy,
                    'privileges' => $privileges[(int) $l->level] ?? [],
                ];
            }
        }

        // the features the app really runs, from the module switches
        $statuses = storage_path('app/modules_statuses.json');
        if (is_file($statuses)) {
            $json = json_decode((string) file_get_contents($statuses), true) ?: [];
            foreach ($json as $name => $on) {
                if ($on) $out['modules'][] = (string) $name;
            }
            sort($out['modules']);
        }

        if (Schema::hasTable('rooms')) {
            $out['rooms'] = [
                'jumlah' => (int) DB::table('rooms')->count(),
                'terbuka' => (int) DB::table('rooms')->where('room_status', 1)->count(),
            ];
        }

        if (Schema::hasTable('users')) {
            $out['users'] = ['jumlah' => (int) DB::table('users')->count()];
        }

        return $out;
    }
}
