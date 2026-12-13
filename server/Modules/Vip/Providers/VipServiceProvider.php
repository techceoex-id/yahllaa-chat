<?php

namespace Modules\Vip\Providers;

use App\Support\FeatureCalls;
use Illuminate\Support\ServiceProvider;
use Modules\Vip\Console\DeleteExpiredVips;
use Modules\Vip\Services\VipService as V;

/** VIP owns every vip.* call. Other modules are never changed: VIP adapts to them. */
class VipServiceProvider extends ServiceProvider
{
    public function register(): void
    {
        self::registerCalls();
    }

    public function boot(): void
    {
        $dir = dirname(__DIR__);
        $this->loadMigrationsFrom($dir . '/Database/Migrations');
        $this->loadRoutesFrom($dir . '/Routes/api.php');
        $this->loadRoutesFrom($dir . '/Routes/admin.php');
        $this->loadTranslationsFrom($dir . '/Resources/lang', 'vip');
        // the coloured name on every user card: the profile, the sheet and any list that reads the user card get the same answer
        $vipColorPart = function ($user): array {
            $color = (string) (\Modules\Vip\Services\VipService::privilegeColor($user) ?? '');

            return ['has_color_name' => $color !== '', 'colored_name' => $color];
        };
        // the user card of every list and sheet
        \App\Support\UserPayload::extend('user_v1', 'vip', $vipColorPart);
        // my_data is the signed-in user's own card: the profile tab draws its name from here, so it needs the same colour
        \App\Support\UserPayload::extend('my_data', 'vip', $vipColorPart);
        // Hide ranking: rewrites the rows of users who hid themselves, after the (signed) Ranking module has answered
        $this->app->make(\Illuminate\Routing\Router::class)->pushMiddlewareToGroup('api', \Modules\Vip\Http\Middleware\HideRankingRows::class);
        if ($this->app->runningInConsole()) {
            $this->commands([DeleteExpiredVips::class]);
        }
        $this->app->booted(function () {
            $this->app->make(\Illuminate\Console\Scheduling\Schedule::class)->command('vip:delete-expired')->hourly();
            // the AI assistant's picture of the app (prices, features) follows the panel within the hour
            $this->app->make(\Illuminate\Console\Scheduling\Schedule::class)->command('ai:context')->hourly();

            // An item a VIP level hands out belongs to the VIP Center, not to the Store: the store's own list of a kind that can be
            // worn (frame, bubble, entrance, wabble, profile frame) leaves it out, while the bag keeps what the user already owns.
            if (class_exists(\Modules\Mall\Services\StoreKindHooks::class)) {
                foreach ([4, 5, 6, 12, 28] as $kind) {
                    \Modules\Mall\Services\StoreKindHooks::register($kind, 'listing', fn ($query) => $query
                        ->where(fn ($q) => $q->where('is_active_for_vip', 0)->orWhereNull('is_active_for_vip')));
                    // the store card prints the ware's level as its VIP tag: an item that is no longer a VIP item must not carry one
                    \Modules\Mall\Services\StoreKindHooks::register($kind, 'decorate', fn ($rows) => $rows->each(function ($ware) {
                        if (empty($ware->is_active_for_vip)) {
                            $ware->level = 0;
                        }
                    }));
                }
            }
        });
    }

    /**
     * FeatureCalls::call($name, $default, ...$args) hands the registered closure only $args: the default belongs to the call site,
     * so none of these closures take it. An answer of null is the "no VIP" answer and the call site's own default stands in for it.
     */
    public static function registerCalls(): void
    {
        $o = 'vip';
        // not a VIP: 'ware' is asked for a colour or a ware row (callers read '' or a non-array as "none"), 'card' for the card (an empty object)
        FeatureCalls::register('vip.card', $o, fn (string $what = 'card', $user = null, array $opts = []) => V::card($what === 'card' || $what === 'wareV2' ? new \stdClass() : '', $what, $user, $opts));
        FeatureCalls::register('vip.privilege_has', $o, fn ($user, $kind = null): bool => V::privilegeHas($user, (int) $kind));
        FeatureCalls::register('vip.privilege_item', $o, fn ($user, $kind = null) => V::privilegeItem($user, (int) $kind));
        FeatureCalls::register('vip.privilege_color', $o, fn ($user, $kind = null): string => (string) (V::privilegeColor($user) ?? ''));
        FeatureCalls::register('vip.holds_level', $o, fn ($user, int $level = 1): bool => V::holdsLevel($user, $level));
        FeatureCalls::register('vip.user_vips', $o, fn ($user): array => V::userVips($user));
        FeatureCalls::register('vip.valid_ids', $o, function (array $userIds = []): array {
            // the Store asks: for these users, which VIP subscriptions (bag rows) are on? Answer: userId => [bagRowId => true].
            // A row that is past its end holds none of its items.
            $ids = array_values(array_unique(array_map('intval', $userIds)));
            if ($ids === []) {
                return [];
            }
            $map = [];
            foreach (\Modules\Vip\Models\VipBagItem::query()
                ->whereIn('user_id', $ids)
                ->where(fn ($q) => $q->whereNull('expires_at')->orWhere('expires_at', '>', now()))
                ->get(['id', 'user_id']) as $row) {
                $map[(int) $row->user_id][(int) $row->id] = true;
            }

            return $map;
        });
        FeatureCalls::register('vip.valid_ids_query', $o, fn () => V::validIdsQuery());
        FeatureCalls::register('vip.dedicate_level', $o, fn ($model, $request, $user) => V::dedicateLevel($model, $request, $user));
        FeatureCalls::register('vip.never_activated', $o, fn ($user, int $level = 1): bool => V::neverActivated($user, $level));
        FeatureCalls::register('vip.activate_on_first_wear', $o, function ($user, int $level = 1) { V::activateOnFirstWear($user, $level); return true; });
        FeatureCalls::register('vip.delete_expired', $o, fn (): int => V::deleteExpired());
    }
}
