<?php

declare(strict_types=1);

namespace Modules\GamesUtd\Services;

use App\Models\User;

/** The coin-game rows of a user (coin_game_users). */
final class EloquentUserGameStats
{
    public function coinsWon(User $user): int|float
    {
        return $user->coinGameUser?->where('type', 1)->sum('coins') ?? 0;
    }

    public function coinsLost(User $user): int|float
    {
        return $user->coinGameUser?->where('type', 0)->sum('coins') ?? 0;
    }

    public function rounds(User $user): int
    {
        return (int) $user->coinGameUser()->count();
    }
}
