<?php

declare(strict_types=1);

namespace Modules\Wallet\Admin\Support;

use App\Admin\Support\PanelSlots;
use App\Admin\Support\UserGridColumns;
use App\Admin\Support\UserGridScopes;
use Illuminate\Http\Request;

/**
 * The coin balance on the PLATFORM admin's user list: `?have_coins=1` keeps the accounts with a balance, richest first (not while the "online" filter is on), and draws the
 * balance column in front of the name. The portals (country, region, BD, the agencies' own) draw none and ignore the filter: a portal account sees the balance of its own
 * account and nothing of anybody else's (owner decision 11-12). The base lists draw and order nothing of it.
 */
final class CoinBalanceUserList
{
    /** the lists that take it (their permission names) */
    public const SCREENS = ['users'];

    public static function register(): void
    {
        // `?coins=1`: every user, with the balance columns. The Users grid selects a short column list, so the two
        // balances have to be added to the query here (the same way have_coins does) or the cells would read null (0).
        PanelSlots::register(UserGridScopes::PLACE, 'show_balances', 'wallet', [
            'screens' => self::SCREENS,
            'apply' => function (object $model, Request $request, string $screen): void {
                if (! self::onPlatform($request) || ! self::columnsAsked($request)) {
                    return;
                }
                $model->addSelect('coin_balance', 'exchange_diamonds');
            },
        ]);

        PanelSlots::register(UserGridScopes::PLACE, 'have_coins', 'wallet', [
            'screens' => self::SCREENS,
            'apply' => function (object $model, Request $request, string $screen): void {
                if (! self::onPlatform($request) || ! self::asked($request) || $request->online == 1) {
                    return;
                }
                $model->addSelect('coin_balance', 'exchange_diamonds')->where('coin_balance', '>', 0)->orderByDesc('coin_balance');
            },
        ]);

        UserGridColumns::hide('coin_balance', 'wallet', ['users']);
        // `?coins=1` shows the columns for EVERY user (the list is not filtered); `?have_coins=1` keeps the old meaning:
        // only the accounts with a balance, richest first, with the columns.
        UserGridColumns::register('coin_balance', 'wallet', 'coins', null, null, self::SCREENS, 5, null, null, function ($column, $grid, string $screen) {
            $column->display(function ($value) {
                $tone = $value > 10000 ? 'success' : ($value > 1000 ? 'warning' : 'neutral');

                return '<span class="pnl-badge pnl-badge--' . $tone . '">' . \App\Admin\Support\DiamondIcon::html('user') . ' <bdi dir="ltr">' . e(number_format((int) $value)) . '</bdi></span>';
            });
        }, null, 'name', fn (): bool => self::onPlatform(request()) && self::columnsAsked(request()));

        UserGridColumns::register('exchange_diamonds', 'wallet', 'diamonds', null, null, self::SCREENS, 6, null, null, function ($column, $grid, string $screen) {
            $column->display(function ($value) {
                $tone = $value > 10000 ? 'success' : ($value > 1000 ? 'warning' : 'neutral');

                return '<span class="pnl-badge pnl-badge--' . $tone . '">' . \App\Admin\Support\DiamondIcon::html('user') . ' <bdi dir="ltr">' . e(number_format((int) $value)) . '</bdi></span>';
            });
        }, null, 'name', fn (): bool => self::onPlatform(request()) && self::columnsAsked(request()));
    }

    /** the columns are shown when the list is asked for balances: have_coins (only holders) or coins (everyone) */
    private static function columnsAsked(Request $request): bool
    {
        return self::asked($request) || $request->coins == 1;
    }

    /** the platform admin's own panel: the portals are served under their own prefix (country, region, bd, ...) */
    private static function onPlatform(Request $request): bool
    {
        return $request->segment(1) === 'admin';
    }

    private static function asked(Request $request): bool
    {
        return $request->have_coins == 1;
    }
}
