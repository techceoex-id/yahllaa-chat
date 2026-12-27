<?php

declare(strict_types=1);

namespace Modules\AgencyApp\Services\Agencies;

use Modules\Gifts\Support\GiftLedger\GiftLedger;
use Modules\Gifts\Support\Gifts\Rows;
use DateTimeInterface;
use Illuminate\Database\Eloquent\Collection as EloquentCollection;
use Illuminate\Pagination\LengthAwarePaginator;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;

/**
 * What a host agency asks about the gifts its members received. The rows are the gifts feature's (gift_logs, each stamped with the
 * receiver's agency); this feature only READS them, through the ledger port's read-only query ({@see Rows::logs()}) and the port's
 * typed questions. Without the gifts feature the query answers nothing: every sum is 0, every list is empty, no SQL is sent.
 */
final class HostGiftReads
{
    /** the column behind a side, fixed here and never taken from the caller */
    private const SIDES = [GiftLedger::SIDE_RECEIVER => 'receiver_id', GiftLedger::SIDE_SENDER => 'sender_id'];

    private static function column(string $side): string
    {
        return self::SIDES[$side] ?? throw new \InvalidArgumentException("not a gift side: {$side}");
    }

    private static function ledger(): GiftLedger
    {
        return app(GiftLedger::class);
    }

    /**
     * gift_logs has many indexes; without a hint MySQL may pick one that lacks receiver_id/sender_id and has to read the
     * table row by row. The (agency_id, created_at) index keeps the range scan on the agency's rows only.
     */
    private static function agencyIndex($query, string $index = 'idx_gift_logs_agency_id_created_at')
    {
        static $exists = null;
        if ($exists === null) {
            try {
                $exists = DB::selectOne('SHOW INDEX FROM gift_logs WHERE Key_name = ?', [$index]) !== null;
            } catch (\Throwable) {
                $exists = false;
            }
        }

        return $exists ? $query->forceIndex($index) : $query;
    }

    /** an agency's board: each receiver (or sender) with SUM(giftPrice) as `exp`, biggest first */
    public static function board(string $side, int $agencyId, ?DateTimeInterface $from = null, ?DateTimeInterface $to = null, ?int $limit = null, bool $positiveOnly = false, bool $withProfile = false): Collection
    {
        $column = self::column($side);

        // No whereHas($side) here: MySQL rewrites it into a semijoin and drives from the users/gift_logs receiver index,
        // scanning millions of rows (and hitting max_execution_time). Rows whose user no longer exists are dropped after.
        $rows = self::agencyIndex(
            Rows::logs()
                ->where('agency_id', $agencyId)
                ->selectRaw("SUM(giftPrice) as exp, {$column}")
                ->with($withProfile ? "{$side}.profile" : $side)
                ->groupBy($column)
                ->when($from !== null && $to !== null, fn ($q) => $q->whereBetween('created_at', [$from, $to]))
                ->when($from !== null && $to === null, fn ($q) => $q->where('created_at', '>=', $from))
                ->when($positiveOnly, fn ($q) => $q->havingRaw('exp > 0'))
                ->orderByDesc('exp')
                ->when($limit !== null, fn ($q) => $q->take($limit))
        )->get();

        return $rows->filter(fn ($row) => $row->{$side} !== null)->values();
    }

    /** the board one page at a time over a window */
    public static function boardPage(string $side, int $agencyId, DateTimeInterface $from, DateTimeInterface $to, int $perPage, ?int $page): LengthAwarePaginator
    {
        return self::ledger()->agencyBoard($side, $from, $to, $agencyId, $perPage, $page);
    }

    public static function monthStars(int $agencyId, int|string $year, int|string $month): Collection
    {
        $rows = Rows::logs()->where('agency_id', $agencyId)
            ->selectRaw('
                SUM(giftPrice) as exp,
                receiver_id,
                EXISTS (
                    SELECT 1 FROM gift_logs gl
                    WHERE gl.receiver_id = gift_logs.receiver_id
                    AND gl.is_finished = 1
                ) as is_kicked
            ')
            ->with('receiver')
            ->groupBy('receiver_id')
            ->whereYear('created_at', $year)
            ->whereMonth('created_at', $month)
            ->having('exp', '>', 0)
            ->orderByDesc('exp')
            ->take(3)
            ->get();

        return $rows->filter(fn ($row) => $row->receiver !== null)->values();
    }

    public static function monthHeroes(int $agencyId, int|string $year, int|string $month): Collection
    {
        $rows = Rows::logs()->where('agency_id', $agencyId)
            ->selectRaw('SUM(giftPrice) as exp, sender_id, is_finished')
            ->with('sender')
            ->whereYear('created_at', $year)
            ->whereMonth('created_at', $month)
            ->where('is_finished', 0)
            ->groupBy('sender_id', 'is_finished')
            ->orderByDesc('exp')
            ->take(3)
            ->get();

        return $rows->filter(fn ($row) => $row->sender !== null)->values();
    }

    public static function sum(int $agencyId, DateTimeInterface $from, DateTimeInterface $to): int|float|string
    {
        return Rows::logs()->where('agency_id', $agencyId)->whereBetween('created_at', [$from, $to])->sum('giftPrice');
    }

    /** the window and the uid filter the agency profile's gift tab and its total share */
    private static function windowed($query, ?DateTimeInterface $from, ?DateTimeInterface $to, ?string $uid)
    {
        return $query->when($from !== null && $to !== null, function ($q) use ($from, $to) {
            $q->whereBetween('created_at', [$from, $to]);
        })->when($uid !== null, function ($q) use ($uid) {
            $q->where(function ($inner) use ($uid) {
                $inner->whereHas('sender', fn ($s) => $s->where('uid', $uid))
                    ->orWhereHas('receiver', fn ($r) => $r->where('uid', $uid));
            });
        });
    }

    public static function filteredTotal(int $agencyId, ?DateTimeInterface $from, ?DateTimeInterface $to, ?string $uid): int|float|string|null
    {
        return self::windowed(Rows::logs()->where('agency_id', $agencyId), $from, $to, $uid)->selectRaw('SUM(giftPrice) AS total')->value('total');
    }

    public static function logsPage(int $agencyId, ?DateTimeInterface $from, ?DateTimeInterface $to, ?string $uid, int $perPage, string $pageName): LengthAwarePaginator
    {
        return self::windowed(Rows::logs()->where('agency_id', $agencyId)->with('receiver.profile', 'sender.profile', 'gift', 'room'), $from, $to, $uid)
            ->orderByDesc('id')
            ->paginate($perPage, ['*'], $pageName);
    }

    /** the three biggest senders of each receiver in a month: receiver id => rows of `exp`, `sender_id` (sender and his profile loaded) */
    public static function topSupporters(int $agencyId, array $receiverIds, int|string $month, int|string $year): array
    {
        $logs = Rows::logs()
            ->where('agency_id', $agencyId)
            ->whereIn('receiver_id', $receiverIds)
            ->whereYear('created_at', $year)->whereMonth('created_at', $month)
            ->selectRaw('sum(giftPrice) as exp, sender_id, receiver_id')
            ->groupBy('receiver_id', 'sender_id')
            ->get();

        $all = new EloquentCollection($logs->all());
        $all->load('sender.profile');

        $kept = $all->filter(fn ($log) => $log->sender !== null)
            ->groupBy('receiver_id')
            ->map(fn ($perReceiver) => $perReceiver->sortByDesc('exp')->take(3)->values()->reject(fn ($log) => $log->exp == 0));

        return $kept->all();
    }

    /** the avatars of the three biggest senders to one receiver in a window */
    public static function supporterAvatars(int $agencyId, int $receiverId, DateTimeInterface $from, DateTimeInterface $to): array
    {
        return Rows::logs()->where('agency_id', $agencyId)
            ->where('receiver_id', $receiverId)
            ->with('sender.profile')
            ->whereBetween('created_at', [$from, $to])
            ->selectRaw('sum(giftPrice) as exp, sender_id')
            ->groupBy('sender_id')->orderByRaw('exp desc')->limit(3)
            ->get()
            ->filter(fn ($log) => $log->exp > 0 && $log->sender !== null)
            ->map(fn ($log) => \App\Support\Avatar::of($log->sender) ?? '')
            ->filter()->values()->toArray();
    }

    /** SUM(giftPrice) a user received in a window (either side open); null when there is nothing */
    public static function receivedSumBetween(int $userId, ?DateTimeInterface $from, ?DateTimeInterface $to): int|float|string|null
    {
        return Rows::logs()->where('receiver_id', $userId)
            ->when($from !== null, fn ($q) => $q->where('created_at', '>=', $from))
            ->when($to !== null, fn ($q) => $q->where('created_at', '<=', $to))
            ->selectRaw('SUM(giftPrice) AS total_diamond')
            ->groupBy('receiver_id')
            ->value('total_diamond');
    }

    /** the class of the gift-log row, for the host diamonds grid; null without the gifts feature */
    public static function logModelClass(): ?string
    {
        $model = Rows::logModel();

        return $model === \Modules\Gifts\Support\Gifts\AbsentGiftLog::class ? null : $model;
    }
}
