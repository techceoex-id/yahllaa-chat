<?php

namespace Modules\GamesUtd\Services\Studio;

use App\Models\User;
use Illuminate\Support\Facades\DB;
use Modules\GamesUtd\Entities\StudioFlow;
use Modules\Wallet\Enum\UserCoinLogType;
use Modules\Wallet\Services\Ledger\CoinCredit;

/**
 * Settles a win the studio wallet held (a line of f_games_utd__wave_flows with status `held`): pay it (release) or
 * not (decline).
 *
 * Both lock the line, then the player, and read the status again under the lock, so a double click or two admins
 * settle a line once. A release also pays under the ledger key `held-<line id>`. The line keeps the amounts of the
 * call and gets the new status, who settled it and when. Settling changes nothing in the studio's net: a win held for
 * a limit of the player or the studio was counted when it was made, and one held for `single_cap` or `no_bet_left`
 * never is.
 */
final class HeldWins
{
    public const RELEASED = 'released';
    public const DECLINED = 'declined';
    public const NOT_HELD = 'not_held';
    public const USER_MISSING = 'user_missing';

    public function release(int $flowId, int $adminId): string
    {
        return DB::transaction(function () use ($flowId, $adminId): string {
            $flow = StudioFlow::whereKey($flowId)->lockForUpdate()->first();
            if ($flow === null || $flow->status !== StudioFlow::HELD || (int) $flow->held < 1) {
                return self::NOT_HELD;
            }
            if (DB::table('users')->where('id', $flow->user_id)->lockForUpdate()->value('id') === null) {
                return self::USER_MISSING;
            }

            CoinCredit::credit(
                User::withoutProfileAppends()->findOrFail($flow->user_id),
                (int) $flow->held,
                UserCoinLogType::ADMIN_ADJUSTMENT, // COIN_GAME lines are merged by a queued job and cannot carry a key
                'game_held_win',
                'held-' . $flow->id,
                'transfer',
                'feature:games',
                $adminId,
            );
            $this->settle($flow, StudioFlow::RELEASED, $adminId, null);

            return self::RELEASED;
        });
    }

    public function decline(int $flowId, int $adminId, ?string $note = null): string
    {
        return DB::transaction(function () use ($flowId, $adminId, $note): string {
            $flow = StudioFlow::whereKey($flowId)->lockForUpdate()->first();
            if ($flow === null || $flow->status !== StudioFlow::HELD || (int) $flow->held < 1) {
                return self::NOT_HELD;
            }
            $this->settle($flow, StudioFlow::DECLINED, $adminId, $note === null || trim($note) === '' ? null : mb_substr(trim($note), 0, 190));

            return self::DECLINED;
        });
    }

    private function settle(StudioFlow $flow, string $status, int $adminId, ?string $note): void
    {
        StudioFlow::whereKey($flow->id)->update(['status' => $status, 'resolved_by' => $adminId, 'resolved_at' => now(), 'note' => $note]);
    }
}
