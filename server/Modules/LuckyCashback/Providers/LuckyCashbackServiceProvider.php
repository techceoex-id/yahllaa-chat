<?php

namespace Modules\LuckyCashback\Providers;

use App\Models\User;
use Illuminate\Support\Facades\Route;
use Illuminate\Support\ServiceProvider;
use Modules\LuckyCashback\Entities\LuckyCashbackRound;
use Modules\LuckyCashback\Services\BalanceCoinPayout;
use Modules\LuckyCashback\Support\CoinPayout;
use Modules\LuckyCashback\Support\LuckyCashbackSettings;

/**
 * What the lucky cashback add-on plugs into the base and the gifts. The module loader lists this provider only while
 * Modules/LuckyCashback is switched on; without it there are no lucky cashback routes, screens or payload, and the gifts run as before.
 *
 * The add-on changes no file of the gifts: it registers itself here (its routes, its views and texts, its part of the app-check
 * payload, the sender's relation) and sends through the gifts' own writer.
 */
class LuckyCashbackServiceProvider extends ServiceProvider
{
    public function register(): void
    {
        // how a cashback reaches the sender's coins; a wallet with its own credit statement binds its class over this one
        $this->app->bindIf(CoinPayout::class, BalanceCoinPayout::class);
    }

    public function boot(): void
    {
        $this->loadTranslationsFrom(module_path('LuckyCashback', 'Resources/lang'), 'lucky_cashback');
        $this->loadJsonTranslationsFrom(module_path('LuckyCashback', 'Resources/lang'));
        $this->loadMigrationsFrom(module_path('LuckyCashback', 'Database/Migrations'));
        $this->loadViewsFrom(module_path('LuckyCashback', 'Resources/views'), 'lucky_cashback');

        if (! $this->app->routesAreCached()) {
            Route::prefix('api')->middleware('api')->group(module_path('LuckyCashback', 'Routes/api.php'));
        }

        // the multipliers and the combo length, delivered on the cold-start check so the gift box has them wherever it opens
        \App\Support\VersionPayload::register('lucky_cashback', 'lucky_cashback', fn (): array => LuckyCashbackSettings::payload());

        // the rounds a user played, for whoever lists them (the panel's rounds screen loads the sender through the round)
        User::resolveRelationUsing('luckyCashbackRounds', fn (User $u) => $u->hasMany(LuckyCashbackRound::class, 'sender_id'));

        // the ban a panel operator can set on sending gifts already guards the send route ('banned:send_gift', the gifts' own)
        \App\Support\ThrottleMessages::register('lucky_cashback', 'Please wait a moment before sending more gifts');

        // A burst of sends is what a combo is; a machine loop is not. The send was 240/min per account, which two accounts
        // could run non-stop and keep every PHP worker busy (the panel shared them and timed out). 60/min per account and
        // 100/min per IP still allow a real combo while a loop is answered with 429 instead of loading the whole server.
        \Illuminate\Support\Facades\RateLimiter::for('lucky_cashback', function (\Illuminate\Http\Request $request) {
            $userId = $request->user()?->getAuthIdentifier();

            return [
                \Illuminate\Cache\RateLimiting\Limit::perMinute(60)->by('lcb:u:' . ($userId ?? $request->ip())),
                \Illuminate\Cache\RateLimiting\Limit::perMinute(100)->by('lcb:ip:' . $request->ip()),
            ];
        });
    }
}
