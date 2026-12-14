<?php

namespace Modules\GamesUtd\Services;

use App\Admin\Presenters\UserPresenter;
use App\Helpers\Common;
use Encore\Admin\Facades\Admin;
use Encore\Admin\Grid;
use Modules\GamesUtd\Entities\CoinGameUser;

/** The "Games" tab of the coin reports. */
final class CoinReportGames
{
    public static function grid(): Grid
    {
        $grid = new Grid(new CoinGameUser());
        $countryID = Common::filteredAreaIds();

        $grid->disableRowSelector();

        $hasDateFilter = filled(request('from_date')) || filled(request('to_date'));

        $grid->model()
            ->when(!$hasDateFilter, fn($q) => $q->whereDate('coin_game_users.created_at', '>=', now()->subDays(7)->toDateString()))
            ->when(
                $countryID,
                fn($q) =>
                $q->whereHas('user', fn($q) => $q->whereIn('country_id', $countryID))
            )
            ->with([
                'game',
                'user',
                'user.profile',
                'user.country',
                'user.senderLevel',
                'user.receiverLevel',
            ])
            ->selectRaw('
        MIN(coin_game_users.created_at) as earliest_created_at,
        coin_game_users.user_id,
        MAX(users.name) as user_name,
        MAX(all_games.name) as game_name,
        SUM(CASE WHEN coin_game_users.type = 1 THEN coin_game_users.coins ELSE 0 END) as total_coins_win,
        SUM(CASE WHEN coin_game_users.type = 0 THEN coin_game_users.coins ELSE 0 END) as total_coins_lose
    ')
            ->leftJoin('users', 'coin_game_users.user_id', '=', 'users.id')
            ->leftJoin('all_games', 'coin_game_users.game_id', '=', 'all_games.id')
            ->groupBy('coin_game_users.user_id', 'all_games.id')
            ->orderByDesc('earliest_created_at');

        $grid->filter(function ($filter) {
            $filter->expand();

            $filter->column(1 / 2, function ($filter) {
                $filter->where(function ($query) {
                    $datt = \App\Helpers\UserCommon::arabicToEnglishNumbers($this->input);
                    $query->whereDate('coin_game_users.created_at', '>=', $datt);
                }, __('from_date'), 'from_date')->date();
            });
            $filter->column(1 / 2, function ($filter) {
                $filter->where(function ($query) {
                    $datt = \App\Helpers\UserCommon::arabicToEnglishNumbers($this->input);

                    $query->whereDate('coin_game_users.created_at', '<=', $datt);
                }, __('to_date'), 'to_date')->date();
            });
            $filter->column(1 / 2, function ($filter) {

                $filter->equal('user_id', __('user'))->select()->ajax('/api/search/users2', 'id', 'name');
            });
        });

        $grid->column('name', __('user'))->display(function () {
            return app(UserPresenter::class)->adminUserCard($this->user);
        });

        $grid->column('game_name', __('game name'));
        $grid->column('total_coins_lose', __('loser'));
        $grid->column('total_coins_win', __('win'));
        $grid->column('earliest_created_at', __('created at'));

        return $grid;
    }

    /** The three totals above the grid. */
    public static function cards(): array
    {
        $subQuery = CoinGameUser::query()
            ->selectRaw('
                    MIN(coin_game_users.created_at) as earliest_created_at,
                    coin_game_users.game_id,
                    coin_game_users.user_id,
                    MAX(users.name) as user_name,
                    SUM(CASE WHEN coin_game_users.type = 1 THEN coin_game_users.coins ELSE 0 END) as total_coins_win,
                    SUM(CASE WHEN coin_game_users.type = 0 THEN coin_game_users.coins ELSE 0 END) as total_coins_lose
                ')
            ->leftJoin('users', 'coin_game_users.user_id', '=', 'users.id')
            ->groupBy('coin_game_users.game_id', 'coin_game_users.user_id');

        if (request('from_date') && request('to_date')) {
            $fromDate = \App\Helpers\UserCommon::arabicToEnglishNumbers(request('from_date'));
            $toDate = \App\Helpers\UserCommon::arabicToEnglishNumbers(request('to_date'));
            $subQuery = $subQuery->whereDate('coin_game_users.created_at', '>=', $fromDate)
                ->whereDate('coin_game_users.created_at', '<=', $toDate);
        }

        if (request('Uid')) {
            $subQuery = $subQuery->where('users.uid', request('Uid'));
        }

        $total = \DB::query()->fromSub($subQuery, 'subquery')
            ->selectRaw('
                    SUM(total_coins_win) as total_win,
                    SUM(total_coins_lose) as total_lose
                ')
            ->first();

        return [
            'total_lose' => $total->total_lose ?? 0,
            'total_win' => $total->total_win ?? 0,
            'difference' => ($total->total_lose ?? 0) - ($total->total_win ?? 0),
        ];
    }
}
