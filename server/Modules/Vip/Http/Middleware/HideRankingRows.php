<?php

namespace Modules\Vip\Http\Middleware;

use Closure;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Modules\Vip\Services\VipService;

/**
 * Hide ranking (VIP privilege 30), applied to what the ranking board has already answered.
 *
 * The Ranking module is signed: its files may not be changed, so the mask is not written into it. This runs after it on `POST /api/ranking`
 * and rewrites only the rows of users who turned Hide ranking on: the name says Mysterious in gold, the picture is the anonymous one, and the
 * frame, VIP icon, country and badges are dropped. Place and score stay, and the row is flagged `hidden` so the app can glow it and not open it.
 */
class HideRankingRows
{
    public function handle(Request $request, Closure $next)
    {
        $response = $next($request);

        if (! $response instanceof JsonResponse || ! $request->isMethod('POST') || trim($request->path(), '/') !== 'api/ranking') {
            return $response;
        }

        try {
            $payload = $response->getData(true);
            if (! is_array($payload)) {
                return $response;
            }
            $changed = false;
            $this->walk($payload, $changed);
            if ($changed) {
                $response->setData($payload);
            }
        } catch (\Throwable $e) {
            // a mask that fails must never take the board down: the board is sent as it was
            report($e);
        }

        return $response;
    }

    /** every row (an array with a user_id and a name) found anywhere in the answer */
    private function walk(array &$node, bool &$changed): void
    {
        foreach ($node as $key => &$value) {
            if (! is_array($value)) {
                continue;
            }
            if (isset($value['user_id']) && array_key_exists('name', $value) && (int) $value['user_id'] > 0) {
                if (VipService::hidesRanking((int) $value['user_id'])) {
                    $value['name'] = VipService::HIDE_RANKING_NAME;
                    $value['avatar'] = VipService::hideRankingAvatar();
                    $value['color_name'] = VipService::HIDE_RANKING_COLOR;
                    $value['frame'] = '';
                    $value['frame_id'] = 0;
                    $value['vip_level'] = 0;
                    $value['vip_level_img'] = '';
                    $value['vip_aspect'] = null;
                    $value['achievement_images'] = [];
                    $value['country'] = null;
                    $value['hidden'] = true;
                    $changed = true;
                } else {
                    $value['hidden'] = false;
                }

                continue;
            }
            $this->walk($value, $changed);
        }
    }
}
