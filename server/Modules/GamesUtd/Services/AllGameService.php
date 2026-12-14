<?php

namespace Modules\GamesUtd\Services;

use Modules\GamesUtd\Http\Resources\AllGameResource;
use Modules\GamesUtd\Repositories\AllGameRepository;

class AllGameService
{
    protected $allGameRepository;

    public function __construct(AllGameRepository $allGameRepository)
    {
        $this->allGameRepository = $allGameRepository;
    }

    public function getCatalogue()
    {
        $allGames = $this->allGameRepository->getAllEnabledGames();
        $fullGames = AllGameResource::collection($allGames)->toArray(request());

        return [
            'full' => $fullGames,
        ];
    }

    public function updateGame($gameId, $user)
    {
        if (!$gameId) {
            return ['status' => 0, 'message' => 'please inter game_id', 'code' => 404];
        }

        $allGame = $this->allGameRepository->findGameById($gameId);

        if (!$allGame) {
            return ['status' => 0, 'message' => 'game not found', 'code' => 404];
        }

        $user->game_id = $gameId;
        $user->save();

        return ['status' => 1, 'message' => 'updated', 'code' => 200];
    }
}
