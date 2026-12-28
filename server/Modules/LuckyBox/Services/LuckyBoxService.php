<?php

declare(strict_types=1);

namespace Modules\LuckyBox\Services;

use App\Models\User;
use App\Support\FeatureCalls;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Modules\LuckyBox\Entities\Box;
use Modules\LuckyBox\Entities\BoxPick;
use Modules\LuckyBox\Entities\BoxUse;
use Modules\LuckyBox\Exceptions\LuckyBoxException;
use Modules\LuckyBox\Http\Resources\BoxUseResource;
use Modules\Wallet\Enum\UserCoinLogType;
use Modules\Wallet\Exceptions\NotInfMoneyException;
use Modules\Wallet\Services\Ledger\CoinCredit;
use Modules\Wallet\Services\Ledger\CoinDebit;

/**
 * Inti Lucky Box: melempar kotak (memotong koin pengirim), menangkap kotak Normal (koin langsung dibagi rata),
 * ikut daftar kotak Super (pemenang diundi saat waktu habis), dan menutup kotak yang kedaluwarsa (refund sisa koin).
 * Semua perpindahan koin lewat Wallet (CoinDebit / CoinCredit) dengan alasan LUCK_BOX, jadi tercatat di ledger fitur `lucky_box`.
 */
final class LuckyBoxService
{
    public const TYPE_NORMAL = 0;
    public const TYPE_SUPER = 1;

    public const ITEM_NAME = 'lucky_box';

    /** @return array{use: BoxUse, balance: int} */
    public static function send(User $sender, int $boxId, int $count, ?int $venueId = null, ?int $fromVenueId = null): array
    {
        $type = Box::query()->find($boxId);
        if (! $type || ! $type->enabled) {
            throw new LuckyBoxException(__('luckybox::feature.box_unavailable'));
        }

        $coins = (int) $type->coins;
        if ($coins < 1) {
            throw new LuckyBoxException(__('luckybox::feature.box_unavailable'));
        }

        $quantityValues = $type->quantities()->pluck('users_num')->map(fn ($v): int => (int) $v)->filter(fn (int $v): bool => $v > 0)->values()->all();
        $maxCount = max(1, (int) $type->users_num, $quantityValues !== [] ? max($quantityValues) : 1);
        $count = max(1, min($count, $maxCount));

        if ($venueId !== null && $venueId > 0) {
            if (FeatureCalls::has('box_venue.find')) {
                $venue = FeatureCalls::call('box_venue.find', null, null, $venueId);
                if (empty($venue)) {
                    throw new LuckyBoxException(__('luckybox::feature.invalid_venue'));
                }
            }
        } else {
            $venueId = null;
        }
        $originVenueId = $venueId ?? (($fromVenueId !== null && $fromVenueId > 0) ? $fromVenueId : null);

        if ((int) $sender->coin_balance < $coins) {
            throw new LuckyBoxException(__('luckybox::feature.not_enough_coins'));
        }

        $minutes = (int) ($type->duration_minutes ?: 0);
        if ($minutes < 1) {
            $fallbackHours = (int) $type->type === self::TYPE_NORMAL
                ? LuckyBoxSettings::normalDurationHours()
                : max(1, min(720, (int) ($type->duration_hours ?: LuckyBoxSettings::normalDurationHours())));
            $minutes = $fallbackHours * 60;
        }
        $minutes = max(1, min(43200, $minutes));
        $durationSeconds = $minutes * 60;

        $result = DB::transaction(function () use ($sender, $type, $count, $coins, $durationSeconds, $venueId, $originVenueId): array {
            $now = now()->timestamp;

            $use = BoxUse::create([
                'box_id' => (int) $type->id,
                'user_id' => (int) $sender->id,
                'venue_id' => $venueId,
                'from_venue_id' => $originVenueId,
                'type' => (int) $type->type,
                'coins' => $coins,
                'users_num' => $count,
                'used_num' => 0,
                'not_used_num' => $count,
                'used_coins' => 0,
                'unused_coins' => $coins,
                'is_closed' => 0,
                'start_at' => $now,
                'end_at' => $now + $durationSeconds,
            ]);

            try {
                $debit = CoinDebit::charge($sender, $coins, UserCoinLogType::LUCK_BOX, 'lucky_box:send:' . $use->id, self::ITEM_NAME);
            } catch (NotInfMoneyException) {
                throw new LuckyBoxException(__('luckybox::feature.not_enough_coins'));
            }

            return ['use' => $use, 'balance' => $debit->balanceAfter];
        });

        /** @var BoxUse $use */
        $use = $result['use']->load(['user', 'box']);
        $payload = ['box' => BoxUseResource::payload($use, (int) $sender->id)];

        if ($use->venue_id) {
            self::sendFrame((int) $use->venue_id, (int) $sender->id, 'showluckybox', $payload);
            if ((int) $use->type === self::TYPE_SUPER) {
                self::sendFrame((int) $use->venue_id, (int) $sender->id, 'bannerSuperBox', $payload);
                self::broadcastPublicRooms((int) $sender->id, 'bannerSuperBox', $payload, (int) $use->venue_id);
            }
        } else {
            // kotak global: tampil di arena dan di semua room publik, plus banner terbang
            self::broadcastPublicRooms((int) $sender->id, 'showluckybox', $payload);
            if ((int) $use->type === self::TYPE_SUPER) {
                self::broadcastPublicRooms((int) $sender->id, 'bannerSuperBox', $payload);
            } else {
                self::broadcastPublicRooms((int) $sender->id, 'bannerLuckyBox', $payload);
            }
        }

        return ['use' => $use, 'balance' => (int) $result['balance']];
    }

    /**
     * Tangkap kotak Normal (koin langsung masuk) atau ikut daftar kotak Super.
     *
     * @return array{box: BoxUse, type: string, coins: int, closed: bool}
     */
    public static function pick(User $user, int $boxUseId): array
    {
        $outcome = DB::transaction(function () use ($user, $boxUseId): array {
            /** @var BoxUse|null $use */
            $use = BoxUse::query()->lockForUpdate()->find($boxUseId);
            if (! $use) {
                throw new LuckyBoxException(__('luckybox::feature.box_closed'));
            }

            $now = now()->timestamp;
            if ((int) $use->is_closed === 1 || (int) $use->not_used_num < 1 || (int) $use->end_at < $now) {
                throw new LuckyBoxException(__('luckybox::feature.box_closed'));
            }
            if (BoxPick::query()->where('box_use_id', $use->id)->where('user_id', $user->id)->exists()) {
                throw new LuckyBoxException(__('luckybox::feature.already_picked'));
            }

            if ($use->venue_id && FeatureCalls::has('box_venue.members')) {
                $members = FeatureCalls::call('box_venue.members', [], (int) $use->venue_id);
                if (is_array($members) && ! in_array((int) $user->id, array_map('intval', $members), true)) {
                    throw new LuckyBoxException(__('luckybox::feature.not_in_room'));
                }
            }

            if ((int) $use->type === self::TYPE_NORMAL) {
                $share = intdiv((int) $use->coins, max(1, (int) $use->users_num));
                $remainingCatchers = max(1, (int) $use->not_used_num);
                $unusedCoins = max(0, (int) $use->unused_coins);
                if ($unusedCoins <= 0) {
                    $reward = 0;
                } elseif ($remainingCatchers <= 1) {
                    // Penangkap terakhir mendapat seluruh sisa koin.
                    $reward = $unusedCoins;
                } else {
                    // Koin acak sesuai keberuntungan di sekitar rata-rata, tetap menyisakan jatah penangkap lain.
                    $average = $unusedCoins / $remainingCatchers;
                    $luckPercent = random_int(35, 190);
                    $reward = (int) floor($average * $luckPercent / 100);
                    $maxForThis = max(1, $unusedCoins - ($remainingCatchers - 1));
                    $minForThis = min($maxForThis, max(1, (int) floor($average * 0.2)));
                    $reward = max($minForThis, min($reward, $maxForThis));
                    $reward = min($reward, $unusedCoins);
                }

                $pick = BoxPick::create([
                    'box_use_id' => (int) $use->id,
                    'user_id' => (int) $user->id,
                    'coins' => $reward,
                    'is_winner' => 1,
                ]);

                if ($reward > 0) {
                    CoinCredit::credit($user, $reward, UserCoinLogType::LUCK_BOX, self::ITEM_NAME, 'lucky_box:pick:' . $pick->id);
                }

                $use->used_num = (int) $use->used_num + 1;
                $use->not_used_num = max(0, (int) $use->not_used_num - 1);
                $use->used_coins = (int) $use->used_coins + $reward;
                $use->unused_coins = max(0, (int) $use->coins - (int) $use->used_coins);

                $closed = false;
                if ((int) $use->not_used_num === 0) {
                    $use->is_closed = 1;
                    $closed = true;
                    $refund = max(0, (int) $use->coins - (int) $use->used_coins);
                    if ($refund > 0) {
                        $owner = User::query()->find($use->user_id);
                        if ($owner) {
                            CoinCredit::credit($owner, $refund, UserCoinLogType::LUCK_BOX, self::ITEM_NAME, 'lucky_box:refund:' . $use->id);
                        }
                    }
                }
                $use->save();

                return ['use' => $use, 'kind' => 'normal', 'coins' => $reward, 'closed' => $closed, 'pick_id' => (int) $pick->id];
            }

            // Super: ikut daftar tunggu; pemenang diundi saat end_at.
            BoxPick::create([
                'box_use_id' => (int) $use->id,
                'user_id' => (int) $user->id,
                'coins' => 0,
                'is_winner' => 0,
            ]);
            $use->not_used_num = max(0, (int) $use->not_used_num - 1);
            $use->save();

            return ['use' => $use, 'kind' => 'super', 'coins' => 0, 'closed' => false, 'pick_id' => 0];
        });

        /** @var BoxUse $use */
        $use = $outcome['use'];

        $use = $use->load(['user', 'box']);
        $winnerPayload = [
            'box' => BoxUseResource::payload($use, (int) $user->id),
            'winner' => ['user_id' => (int) $user->id, 'coins' => (int) $outcome['coins']],
        ];
        $hidePayload = ['box_id' => (int) $use->id];

        if ($use->venue_id) {
            if ($outcome['kind'] === 'normal') {
                self::sendFrame((int) $use->venue_id, (int) $user->id, 'winnerLuckyBox', $winnerPayload);
            }
            if ($outcome['closed']) {
                self::sendFrame((int) $use->venue_id, (int) $user->id, 'hideluckybox', $hidePayload);
            }
        } elseif ($outcome['kind'] === 'normal') {
            self::broadcastPublicRooms((int) $user->id, 'winnerLuckyBox', $winnerPayload);
            if ($outcome['closed']) {
                self::broadcastPublicRooms((int) $user->id, 'hideluckybox', $hidePayload);
            }
        }

        return [
            'box' => $use,
            'type' => (string) $outcome['kind'],
            'coins' => (int) $outcome['coins'],
            'closed' => (bool) $outcome['closed'],
        ];
    }

    /** Tutup semua kotak yang waktunya habis. Mengembalikan jumlah kotak yang ditutup. */
    public static function closeExpired(): int
    {
        $ids = BoxUse::query()
            ->where('is_closed', 0)
            ->where('end_at', '<=', now()->timestamp)
            ->orderBy('id')
            ->pluck('id')
            ->all();

        $closed = 0;
        foreach ($ids as $id) {
            try {
                if (self::closeOne((int) $id) !== null) {
                    $closed++;
                }
            } catch (\Throwable $e) {
                Log::error('luckybox.close_failed', ['box_use_id' => $id, 'error' => $e->getMessage()]);
            }
        }

        return $closed;
    }

    /** @return array{box: BoxUse, winners: list<array{user_id: int, coins: int}>}|null */
    public static function closeOne(int $boxUseId): ?array
    {
        $outcome = DB::transaction(function () use ($boxUseId): ?array {
            /** @var BoxUse|null $use */
            $use = BoxUse::query()->lockForUpdate()->find($boxUseId);
            if (! $use || (int) $use->is_closed === 1 || (int) $use->end_at > now()->timestamp) {
                return null;
            }

            if ((int) $use->type === self::TYPE_NORMAL) {
                $refund = max(0, (int) $use->coins - (int) $use->used_coins);
                if ($refund > 0) {
                    $owner = User::query()->find($use->user_id);
                    if ($owner) {
                        CoinCredit::credit($owner, $refund, UserCoinLogType::LUCK_BOX, self::ITEM_NAME, 'lucky_box:refund:' . $use->id);
                    }
                }
                $use->unused_coins = $refund;
                $use->is_closed = 1;
                $use->save();

                return ['use' => $use, 'winners' => []];
            }

            // Super: undi pemenang dari daftar tunggu, potong biaya fitur, sisa dikembalikan ke pengirim.
            $picks = BoxPick::query()
                ->where('box_use_id', $use->id)
                ->where('is_winner', 0)
                ->orderBy('id')
                ->get();

            $coins = (int) $use->coins;
            $per = 0;
            if ($picks->isNotEmpty()) {
                $percent = LuckyBoxSettings::superPercent();
                $fee = (int) floor($coins * $percent / 100);
                $distributable = $coins - $fee;
                $per = intdiv($distributable, $picks->count());
                if ($per < 1) {
                    $per = 0;
                }
            }

            $winners = [];
            if ($per > 0) {
                foreach ($picks as $pick) {
                    $winner = User::query()->find($pick->user_id);
                    if (! $winner) {
                        continue;
                    }
                    CoinCredit::credit($winner, $per, UserCoinLogType::LUCK_BOX, self::ITEM_NAME, 'lucky_box:win:' . $pick->id);
                    $pick->coins = $per;
                    $pick->is_winner = 1;
                    $pick->save();
                    $winners[] = ['user_id' => (int) $pick->user_id, 'coins' => $per];
                }
            }

            if ($winners !== []) {
                $usedCoins = $per * count($winners);
                $refund = max(0, $coins - $usedCoins);
                if ($refund > 0) {
                    $owner = User::query()->find($use->user_id);
                    if ($owner) {
                        CoinCredit::credit($owner, $refund, UserCoinLogType::LUCK_BOX, self::ITEM_NAME, 'lucky_box:refund:' . $use->id);
                    }
                }
                $use->used_num = count($winners);
                $use->used_coins = $usedCoins;
                $use->unused_coins = $refund;
            } else {
                $owner = User::query()->find($use->user_id);
                if ($owner && $coins > 0) {
                    CoinCredit::credit($owner, $coins, UserCoinLogType::LUCK_BOX, self::ITEM_NAME, 'lucky_box:refund:' . $use->id);
                }
                $use->used_num = 0;
                $use->used_coins = 0;
                $use->unused_coins = $coins;
            }

            $use->is_closed = 1;
            $use->save();

            return ['use' => $use, 'winners' => $winners];
        });

        if ($outcome === null) {
            return null;
        }

        /** @var BoxUse $use */
        $use = $outcome['use'];

        $use = $use->load(['user', 'box']);
        if ((int) $use->type === self::TYPE_SUPER) {
            $payload = [
                'box' => BoxUseResource::payload($use, null),
                'winners' => $outcome['winners'],
            ];
            if ($use->venue_id) {
                self::sendFrame((int) $use->venue_id, (int) $use->user_id, 'bannerSuperBox', $payload);
                self::sendFrame((int) $use->venue_id, (int) $use->user_id, 'winnerLuckyBox', $payload);
            }
            // pemenang Super Box diumumkan ke semua room publik
            self::broadcastPublicRooms((int) $use->user_id, 'bannerSuperBox', $payload, $use->venue_id ? (int) $use->venue_id : null);
            self::broadcastPublicRooms((int) $use->user_id, 'winnerLuckyBox', $payload, $use->venue_id ? (int) $use->venue_id : null);
        } else {
            $hidePayload = ['box_id' => (int) $use->id];
            if ($use->venue_id) {
                self::sendFrame((int) $use->venue_id, (int) $use->user_id, 'hideluckybox', $hidePayload);
            } else {
                self::broadcastPublicRooms((int) $use->user_id, 'hideluckybox', $hidePayload);
            }
        }

        return $outcome;
    }

    /** Kirim satu frame ke room (venue) lewat VoiceRooms; diam saja kalau modul room tidak aktif. */
    public static function sendFrame(int $venueId, int $fromUserId, string $message, array $payload = []): void
    {
        if (! FeatureCalls::has('box_venue.frame')) {
            return;
        }

        $frame = json_encode([
            'messageContent' => array_merge(['message' => $message], $payload),
        ], JSON_UNESCAPED_UNICODE);

        try {
            FeatureCalls::call('box_venue.frame', null, $venueId, $fromUserId, (string) $frame);
        } catch (\Throwable $e) {
            Log::warning('luckybox.frame_failed', ['venue_id' => $venueId, 'message' => $message, 'error' => $e->getMessage()]);
        }
    }

    /** Kirim satu frame ke semua room publik (VoiceRooms: box_venue.public_ids); $excludeVenueId dilewati supaya room itu tidak dapat dua kali. */
    public static function broadcastPublicRooms(int $fromUserId, string $message, array $payload = [], ?int $excludeVenueId = null): int
    {
        if (! FeatureCalls::has('box_venue.public_ids')) {
            return 0;
        }

        try {
            $ids = FeatureCalls::call('box_venue.public_ids', []);
        } catch (\Throwable $e) {
            Log::warning('luckybox.public_ids_failed', ['error' => $e->getMessage()]);

            return 0;
        }
        if (! is_array($ids)) {
            return 0;
        }

        $sent = 0;
        foreach (array_slice($ids, 0, 500) as $id) {
            $venueId = (int) $id;
            if ($venueId < 1 || ($excludeVenueId !== null && $venueId === $excludeVenueId)) {
                continue;
            }
            self::sendFrame($venueId, $fromUserId, $message, $payload);
            $sent++;
        }

        return $sent;
    }

    /** Kotak Super terakhir yang sudah selesai dengan pemenang (untuk banner di arena), 24 jam terakhir. */
    public static function latestSuperBanner(): ?array
    {
        $use = BoxUse::query()
            ->with(['picks' => fn ($q) => $q->where('is_winner', 1), 'user'])
            ->where('type', self::TYPE_SUPER)
            ->where('is_closed', 1)
            ->where('end_at', '>=', now()->timestamp - 86400)
            ->orderByDesc('end_at')
            ->first();

        if (! $use || $use->picks->isEmpty()) {
            return null;
        }

        return [
            'box_id' => (int) $use->id,
            'coins' => (int) $use->coins,
            'end_at' => (int) $use->end_at,
            'winners' => $use->picks->map(fn (BoxPick $p): array => [
                'user_id' => (int) $p->user_id,
                'coins' => (int) $p->coins,
            ])->values()->all(),
        ];
    }
}
