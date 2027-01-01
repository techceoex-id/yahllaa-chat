<?php

declare(strict_types=1);

namespace Modules\EventWeeklyStar\Services;

use App\Models\User;
use App\Support\FeatureCalls;
use Carbon\Carbon;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Modules\EventWeeklyStar\Entities\WeeklyStarAward;
use Modules\EventWeeklyStar\Entities\WeeklyStarEdition;
use Modules\EventWeeklyStar\Entities\WeeklyStarRankPrize;
use Modules\EventWeeklyStar\Entities\WeeklyStarTargetPrize;
use Modules\Wallet\Enum\UserCoinLogType;
use Modules\Wallet\Services\Ledger\CoinCredit;

class WeeklyStarService
{
    public static function cardWindow(): ?array
    {
        $edition = self::featuredEdition();
        if (! $edition || ! $edition->start_at || ! $edition->end_at) {
            return null;
        }

        return [
            'starts_at' => Carbon::parse($edition->start_at),
            'ends_at' => Carbon::parse($edition->end_at),
        ];
    }

    public static function featuredEdition(?Carbon $now = null): ?WeeklyStarEdition
    {
        $now ??= now();

        return WeeklyStarEdition::query()
                ->where('status', 'active')
                ->where('start_at', '<=', $now)
                ->where('end_at', '>=', $now)
                ->orderByDesc('start_at')
                ->first()
            ?? WeeklyStarEdition::query()
                ->where('status', 'active')
                ->where('start_at', '>', $now)
                ->orderBy('start_at')
                ->first()
            ?? WeeklyStarEdition::query()
                ->where('status', 'active')
                ->where('end_at', '<', $now)
                ->where('end_at', '>=', $now->copy()->subDays(7))
                ->orderByDesc('end_at')
                ->first();
    }

    public function rankings(WeeklyStarEdition $edition, string $board, int $limit = 50): array
    {
        $column = $board === 'receiver' ? 'receiver_id' : 'sender_id';
        $query = $this->baseQuery($edition, $column);

        $rows = $query
            ->selectRaw($column . ' as user_id, SUM(giftPrice * giftNum) as total')
            ->groupBy($column)
            ->orderByDesc('total')
            ->limit($limit)
            ->get();

        $users = User::query()->whereIn('id', $rows->pluck('user_id')->all())->get()->keyBy('id');

        return $rows->map(function ($row) use ($users): array {
            $user = $users->get($row->user_id);

            $avatarPath = $user ? \App\Support\Avatar::of($user) : null;
            $avatarUrl = $avatarPath ? (string) getImagePath($avatarPath) : '';

            return [
                'user_id' => (int) $row->user_id,
                'name' => (string) ($user->name ?? ('User #' . $row->user_id)),
                'uid' => (string) ($user->uid ?? ''),
                'avatar' => $avatarUrl,
                'total' => (float) $row->total,
            ];
        })->all();
    }

    public function userTotal(WeeklyStarEdition $edition, string $board, int $userId): float
    {
        $column = $board === 'receiver' ? 'receiver_id' : 'sender_id';

        return (float) $this->baseQuery($edition, $column)
            ->where($column, $userId)
            ->sum(DB::raw('giftPrice * giftNum'));
    }

    private function baseQuery(WeeklyStarEdition $edition, string $column)
    {
        $query = DB::table('gift_logs')
            ->where('created_at', '>=', $edition->start_at)
            ->where('created_at', '<', $edition->end_at);

        $gifts = array_values(array_filter(array_map('intval', $edition->gift_ids ?? [])));
        if ($gifts !== []) {
            $query->whereIn('giftId', $gifts);
        }

        return $query;
    }

    /**
     * Pay rank prizes and achievement-target prizes for an edition.
     *
     * @return array{paid:int,pending:int,skipped:int}
     */
    public function settle(WeeklyStarEdition $edition, bool $force = false): array
    {
        if (! $force && $edition->end_at && $edition->end_at->isFuture()) {
            return ['paid' => 0, 'pending' => 0, 'skipped' => 0];
        }

        $totals = ['paid' => 0, 'pending' => 0, 'skipped' => 0];
        $rankings = [
            'sender' => $this->rankings($edition, 'sender', 5000),
            'receiver' => $this->rankings($edition, 'receiver', 5000),
        ];

        foreach ($edition->rankPrizes()->get() as $prize) {
            /** @var WeeklyStarRankPrize $prize */
            $boards = $prize->board === 'both' ? ['sender', 'receiver'] : [$prize->board];
            foreach ($boards as $board) {
                foreach ($rankings[$board] ?? [] as $index => $row) {
                    $rank = $index + 1;
                    if ($rank < (int) $prize->rank_from || $rank > (int) $prize->rank_to) {
                        continue;
                    }
                    $result = $this->recordAward(
                        $edition,
                        'rank',
                        $board,
                        (int) $row['user_id'],
                        $rank,
                        null,
                        $prize->prize_name,
                        (int) $prize->coins,
                        $prize->ware_id ? (int) $prize->ware_id : null,
                        $prize->ware_days ? (int) $prize->ware_days : null,
                        'rank:' . $prize->id . ':' . $board . ':' . $rank . ':' . $row['user_id']
                    );
                    $totals[$result]++;
                }
            }
        }

        foreach ($edition->targetPrizes()->get() as $prize) {
            /** @var WeeklyStarTargetPrize $prize */
            $boards = $prize->board === 'both' ? ['sender', 'receiver'] : [$prize->board];
            foreach ($boards as $board) {
                foreach ($rankings[$board] ?? [] as $row) {
                    if ((float) $row['total'] < (float) $prize->target_value) {
                        continue;
                    }
                    $result = $this->recordAward(
                        $edition,
                        'target',
                        $board,
                        (int) $row['user_id'],
                        null,
                        (int) $prize->target_value,
                        $prize->prize_name,
                        (int) $prize->coins,
                        $prize->ware_id ? (int) $prize->ware_id : null,
                        $prize->ware_days ? (int) $prize->ware_days : null,
                        'target:' . $prize->id . ':' . $board . ':' . $row['user_id']
                    );
                    $totals[$result]++;
                }
            }
        }

        if (! $edition->settled_at) {
            $edition->settled_at = now();
            $edition->save();
        }

        return $totals;
    }

    private function recordAward(
        WeeklyStarEdition $edition,
        string $kind,
        string $board,
        int $userId,
        ?int $rankNo,
        ?int $targetValue,
        string $prizeName,
        int $coins,
        ?int $wareId,
        ?int $wareDays,
        string $suffix
    ): string {
        $awardKey = 'ws:' . $edition->id . ':' . $suffix;
        if (WeeklyStarAward::query()->where('award_key', $awardKey)->exists()) {
            return 'skipped';
        }

        $hasAutomaticPrize = $coins > 0 || $wareId !== null;
        $award = WeeklyStarAward::query()->create([
            'edition_id' => $edition->id,
            'user_id' => $userId,
            'kind' => $kind,
            'board' => $board,
            'rank_no' => $rankNo,
            'target_value' => $targetValue,
            'prize_name' => $prizeName,
            'coins' => $coins,
            'ware_id' => $wareId,
            'ware_days' => $wareDays,
            'status' => $hasAutomaticPrize ? 'pending' : 'manual',
            'award_key' => $awardKey,
        ]);

        if (! $hasAutomaticPrize) {
            return 'pending';
        }

        $user = User::query()->find($userId);
        if (! $user) {
            return 'pending';
        }

        $allOk = true;

        if ($coins > 0) {
            try {
                CoinCredit::credit(
                    $user,
                    $coins,
                    UserCoinLogType::WEEKLY_STAR,
                    $prizeName,
                    'weekly-star:' . $awardKey
                );
            } catch (\Throwable $e) {
                $allOk = false;
                Log::warning('Weekly Star coin prize payout failed', [
                    'award_id' => $award->id,
                    'edition_id' => $edition->id,
                    'user_id' => $userId,
                    'error' => $e->getMessage(),
                ]);
            }
        }

        if ($wareId !== null) {
            try {
                $granted = FeatureCalls::has('mall.grant_ware')
                    && FeatureCalls::call('mall.grant_ware', false, $user, $wareId, $wareDays, 'weekly-star');
                if (! $granted) {
                    $allOk = false;
                    Log::warning('Weekly Star store prize grant failed', [
                        'award_id' => $award->id,
                        'edition_id' => $edition->id,
                        'user_id' => $userId,
                        'ware_id' => $wareId,
                    ]);
                }
            } catch (\Throwable $e) {
                $allOk = false;
                Log::warning('Weekly Star store prize grant error', [
                    'award_id' => $award->id,
                    'edition_id' => $edition->id,
                    'user_id' => $userId,
                    'ware_id' => $wareId,
                    'error' => $e->getMessage(),
                ]);
            }
        }

        if ($allOk) {
            $award->status = 'paid';
            $award->paid_at = now();
            $award->save();

            return 'paid';
        }

        return 'pending';
    }
}
