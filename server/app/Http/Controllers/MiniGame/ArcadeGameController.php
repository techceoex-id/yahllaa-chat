<?php

namespace App\Http\Controllers\MiniGame;

use App\Exceptions\NotInfMoneyException;
use App\Helpers\Common;
use App\Http\Controllers\Controller;
use App\Models\User;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Laravel\Sanctum\PersonalAccessToken;
use Modules\Wallet\Enum\UserCoinLogType;
use Modules\Wallet\Services\Ledger\CoinCredit;
use Modules\Wallet\Services\Ledger\CoinDebit;

/**
 * Wallet game mandiri Teen Patti & Food Wheel.
 *
 * Token pengguna dari URL yang ditambahkan aplikasi (?token=) dipakai untuk
 * membaca saldo users.coin_balance, memotong taruhan lewat CoinDebit dan
 * membayar kemenangan lewat CoinCredit. Hasil ronde diundi dan disimpan di
 * server, jadi halaman game tidak bisa menentukan kartu/roda atau nominal menang.
 */
class ArcadeGameController extends Controller
{
    private const GAMES = [
        'teenpatti' => [
            'title' => 'Teen Patti',
            'prefix' => 'teenpatti',
            'duration_ms' => 15000,
            'min' => 100,
            'max' => 100000,
            'chips' => [100, 1000, 10000, 50000, 100000],
            'multiplier' => 2.9,
        ],
        'food-wheel' => [
            'title' => 'Food Wheel',
            'prefix' => 'food_wheel',
            'duration_ms' => 20000,
            'min' => 10000,
            'max' => 100000,
            'chips' => [10000, 50000, 100000],
        ],
    ];

    private const FOODS = [
        ['id' => 'apple', 'name' => 'Apple', 'mult' => 5, 'weight' => 19],
        ['id' => 'lemon', 'name' => 'Lemon', 'mult' => 5, 'weight' => 19],
        ['id' => 'straw', 'name' => 'Strawberry', 'mult' => 5, 'weight' => 19],
        ['id' => 'mango', 'name' => 'Mango', 'mult' => 5, 'weight' => 19],
        ['id' => 'fish', 'name' => 'Fish', 'mult' => 10, 'weight' => 9],
        ['id' => 'burger', 'name' => 'Burger', 'mult' => 15, 'weight' => 6],
        ['id' => 'pizza', 'name' => 'Pizza', 'mult' => 25, 'weight' => 4],
        ['id' => 'chicken', 'name' => 'Chicken', 'mult' => 45, 'weight' => 2],
    ];

    private const SEATS = ['A', 'B', 'C'];

    private const HAND_LABELS = [
        5 => 'Trail',
        4 => 'Pure Sequence',
        3 => 'Sequence',
        2 => 'Color',
        1 => 'Pair',
        0 => 'High Card',
    ];

    public function me(Request $request, string $game): JsonResponse
    {
        $user = $this->user($request);
        if ($user === null) {
            return $this->noSession();
        }
        $config = $this->gameConfig($game);
        if ($config === null) {
            return $this->fail('Game tidak dikenal.', 404);
        }

        return response()->json(['ok' => true, 'data' => [
            'name' => (string) $user->name,
            'balance' => $this->balance($user),
            'server_now_ms' => $this->nowMs(),
            'settings' => $this->settingsFor($game),
        ]]);
    }

    public function round(Request $request, string $game): JsonResponse
    {
        $user = $this->user($request);
        if ($user === null) {
            return $this->noSession();
        }
        $config = $this->gameConfig($game);
        if ($config === null) {
            return $this->fail('Game tidak dikenal.', 404);
        }

        $data = $request->validate(['key' => ['required', 'string', 'max:64']]);
        $key = $this->cleanKey((string) $data['key']);
        if ($key === '') {
            return $this->fail('Kunci ronde tidak sah.');
        }

        $existing = $this->findRound((int) $user->getKey(), $game, $key);
        if ($existing !== null) {
            return $this->roundAnswer($existing);
        }

        $nowMs = $this->nowMs();
        $endsAt = $nowMs + (int) $config['duration_ms'];
        $resultData = $game === 'teenpatti' ? $this->dealTeenPatti() : $this->spinFoodWheel();
        $betData = $game === 'teenpatti'
            ? ['bets' => ['A' => 0, 'B' => 0, 'C' => 0], 'keys' => []]
            : ['bets' => array_fill_keys(array_column(self::FOODS, 'id'), 0), 'keys' => []];

        try {
            DB::table('arcade_game_rounds')->insert([
                'user_id' => $user->getKey(),
                'game' => $game,
                'round_key' => $key,
                'bet_data' => json_encode($betData),
                'result_data' => json_encode($resultData),
                'bet_amount' => 0,
                'win_amount' => 0,
                'ends_at_ms' => $endsAt,
                'settled_at' => null,
                'created_at' => now(),
                'updated_at' => now(),
            ]);
        } catch (UniqueConstraintViolationException) {
            $again = $this->findRound((int) $user->getKey(), $game, $key);
            if ($again !== null) {
                return $this->roundAnswer($again);
            }
            throw new \RuntimeException('Ronde gagal dibuat.');
        }

        $row = $this->findRound((int) $user->getKey(), $game, $key);
        if ($row === null) {
            return $this->fail('Ronde gagal dibuat.', 500);
        }

        return $this->roundAnswer($row);
    }

    public function bet(Request $request, string $game): JsonResponse
    {
        $user = $this->user($request);
        if ($user === null) {
            return $this->noSession();
        }
        $config = $this->gameConfig($game);
        if ($config === null) {
            return $this->fail('Game tidak dikenal.', 404);
        }

        $rules = [
            'round_key' => ['required', 'string', 'max:64'],
            'amount' => ['required', 'integer', 'min:' . (int) $this->settingsFor($game)['min_bet'], 'max:' . (int) $this->settingsFor($game)['max_bet']],
            'key' => ['required', 'string', 'max:64'],
        ];
        if ($game === 'teenpatti') {
            $rules['seat'] = ['required', 'string', 'in:A,B,C'];
        } else {
            $rules['food_id'] = ['required', 'string', 'in:' . implode(',', array_column(self::FOODS, 'id'))];
        }
        $data = $request->validate($rules);

        $roundKey = $this->cleanKey((string) $data['round_key']);
        $key = $this->cleanKey((string) $data['key']);
        if ($roundKey === '' || $key === '') {
            return $this->fail('Kunci taruhan tidak sah.');
        }
        $amount = (int) $data['amount'];
        $target = $game === 'teenpatti' ? (string) $data['seat'] : (string) $data['food_id'];

        try {
            return DB::transaction(function () use ($user, $game, $config, $roundKey, $key, $amount, $target) {
                $row = DB::table('arcade_game_rounds')
                    ->where('user_id', $user->getKey())
                    ->where('game', $game)
                    ->where('round_key', $roundKey)
                    ->lockForUpdate()
                    ->first();

                if ($row === null) {
                    return $this->fail('Ronde tidak ditemukan.', 404);
                }
                if ($row->settled_at !== null) {
                    return $this->fail('Ronde sudah selesai.');
                }
                if ($this->nowMs() > ((int) $row->ends_at_ms + 2000)) {
                    return $this->fail('Waktu taruhan sudah habis.');
                }

                $betData = json_decode((string) $row->bet_data, true);
                if (! is_array($betData)) {
                    $betData = ['bets' => [], 'keys' => []];
                }
                $betData['bets'] = is_array($betData['bets'] ?? null) ? $betData['bets'] : [];
                $betData['keys'] = is_array($betData['keys'] ?? null) ? $betData['keys'] : [];

                if (in_array($key, $betData['keys'], true)) {
                    return $this->betAnswer($user, $game, $row, $betData, true);
                }

                // COIN_GAME is a merged ledger type (its log row is folded by a queue job), so the
                // once-only guard is the round lock + bet key list above, not a ledger idempotency key.
                $balanceAfter = CoinDebit::chargeMerged(
                    $user,
                    $amount,
                    UserCoinLogType::COIN_GAME,
                    $config['title'],
                );

                $betData['bets'][$target] = (int) ($betData['bets'][$target] ?? 0) + $amount;
                $betData['keys'][] = $key;
                $row->bet_amount = (int) $row->bet_amount + $amount;
                $row->bet_data = json_encode($betData);

                DB::table('arcade_game_rounds')->where('id', $row->id)->update([
                    'bet_data' => $row->bet_data,
                    'bet_amount' => $row->bet_amount,
                    'updated_at' => now(),
                ]);

                return $this->betAnswer($user, $game, $row, $betData, false, $balanceAfter);
            });
        } catch (NotInfMoneyException) {
            return $this->fail('Koin tidak cukup.', 402);
        }
    }

    public function settle(Request $request, string $game): JsonResponse
    {
        $user = $this->user($request);
        if ($user === null) {
            return $this->noSession();
        }
        $config = $this->gameConfig($game);
        if ($config === null) {
            return $this->fail('Game tidak dikenal.', 404);
        }

        $data = $request->validate(['round_key' => ['required', 'string', 'max:64']]);
        $roundKey = $this->cleanKey((string) $data['round_key']);
        if ($roundKey === '') {
            return $this->fail('Kunci ronde tidak sah.');
        }

        return DB::transaction(function () use ($user, $game, $config, $roundKey) {
            $row = DB::table('arcade_game_rounds')
                ->where('user_id', $user->getKey())
                ->where('game', $game)
                ->where('round_key', $roundKey)
                ->lockForUpdate()
                ->first();

            if ($row === null) {
                return $this->fail('Ronde tidak ditemukan.', 404);
            }
            if ($row->settled_at !== null) {
                return $this->settleAnswer($user, $game, $row, true);
            }
            if ($this->nowMs() + 500 < (int) $row->ends_at_ms) {
                return $this->fail('Ronde belum selesai.');
            }

            $betData = json_decode((string) $row->bet_data, true);
            $resultData = json_decode((string) $row->result_data, true);
            $bets = is_array($betData['bets'] ?? null) ? $betData['bets'] : [];
            $win = 0;

            if ($game === 'teenpatti') {
                $winner = (string) ($resultData['winner'] ?? 'A');
                $win = (int) floor(((int) ($bets[$winner] ?? 0)) * (float) $config['multiplier']);
            } else {
                $foodId = (string) ($resultData['food_id'] ?? '');
                $mult = (int) ($resultData['mult'] ?? 0);
                $win = ((int) ($bets[$foodId] ?? 0)) * $mult;
            }

            $balance = $this->balance($user);
            if ($win > 0) {
                // Settled once under the round row lock; COIN_GAME cannot carry a ledger key.
                $balance = (int) CoinCredit::credit(
                    $user,
                    $win,
                    UserCoinLogType::COIN_GAME,
                    $config['title'],
                );
            }

            DB::table('arcade_game_rounds')->where('id', $row->id)->update([
                'win_amount' => $win,
                'settled_at' => now(),
                'updated_at' => now(),
            ]);
            $row->win_amount = $win;
            $row->settled_at = now();

            return $this->settleAnswer($user, $game, $row, false, $balance);
        });
    }

    private function gameConfig(string $game): ?array
    {
        return self::GAMES[$game] ?? null;
    }

    /** @return array{min_bet:int,max_bet:int,chips:list<int>,multiplier?:float,foods?:list<array<string,mixed>>} */
    private function settingsFor(string $game): array
    {
        $config = self::GAMES[$game];
        $prefix = (string) $config['prefix'];
        $min = max(1, $this->configInt($prefix . '_min_bet', (int) $config['min'], 1));
        $max = max($min, $this->configInt($prefix . '_max_bet', (int) $config['max'], $min));

        $chips = [];
        foreach ((array) $config['chips'] as $i => $default) {
            $value = $this->configInt($prefix . '_chip_' . ($i + 1), (int) $default, 1);
            if ($value >= $min && $value <= $max) {
                $chips[$value] = $value;
            }
        }
        if ($chips === []) {
            $chips[$min] = $min;
        }
        $chips = array_values($chips);
        sort($chips);

        $out = ['min_bet' => $min, 'max_bet' => $max, 'chips' => $chips];
        if ($game === 'teenpatti') {
            $out['multiplier'] = (float) $config['multiplier'];
        } else {
            $out['foods'] = array_map(static fn (array $f): array => [
                'id' => $f['id'],
                'name' => $f['name'],
                'mult' => $f['mult'],
            ], self::FOODS);
        }

        return $out;
    }

    private function configInt(string $key, int $default, int $min): int
    {
        $raw = Common::getConfig($key);
        if ($raw === null || trim((string) $raw) === '' || ! is_numeric($raw)) {
            return $default;
        }

        return max($min, (int) $raw);
    }

    private function user(Request $request): ?User
    {
        $token = (string) ($request->bearerToken() ?: $request->query('token', ''));
        if ($token === '') {
            return null;
        }
        $access = PersonalAccessToken::findToken($token);
        $user = $access?->tokenable;

        return $user instanceof User ? $user : null;
    }

    private function balance(User $user): int
    {
        return (int) DB::table('users')->where('id', $user->getKey())->value('coin_balance');
    }

    private function nowMs(): int
    {
        return (int) floor(microtime(true) * 1000);
    }

    private function cleanKey(string $key): string
    {
        return (string) preg_replace('/[^A-Za-z0-9_.:-]/', '', $key);
    }

    private function findRound(int $userId, string $game, string $roundKey): ?object
    {
        return DB::table('arcade_game_rounds')
            ->where('user_id', $userId)
            ->where('game', $game)
            ->where('round_key', $roundKey)
            ->first();
    }

    private function roundAnswer(object $row): JsonResponse
    {
        return response()->json(['ok' => true, 'data' => [
            'round_key' => (string) $row->round_key,
            'ends_at_ms' => (int) $row->ends_at_ms,
            'server_now_ms' => $this->nowMs(),
        ]]);
    }

    private function betAnswer(User $user, string $game, object $row, array $betData, bool $replay, ?int $balance = null): JsonResponse
    {
        return response()->json(['ok' => true, 'data' => [
            'round_key' => (string) $row->round_key,
            'bets' => $betData['bets'],
            'total_bet' => (int) $row->bet_amount,
            'balance' => $balance ?? $this->balance($user),
            'replay' => $replay,
        ]]);
    }

    private function settleAnswer(User $user, string $game, object $row, bool $replay, ?int $balance = null): JsonResponse
    {
        $betData = json_decode((string) $row->bet_data, true);
        $resultData = json_decode((string) $row->result_data, true);
        $bets = is_array($betData['bets'] ?? null) ? $betData['bets'] : [];
        $data = [
            'round_key' => (string) $row->round_key,
            'bets' => $bets,
            'total_bet' => (int) $row->bet_amount,
            'win' => (int) $row->win_amount,
            'balance' => $balance ?? $this->balance($user),
            'replay' => $replay,
        ];
        if ($game === 'teenpatti') {
            $data['hands'] = $resultData['hands'] ?? [];
            $data['results'] = $resultData['results'] ?? [];
            $data['winner'] = $resultData['winner'] ?? 'A';
        } else {
            $data['winner'] = (int) ($resultData['winner'] ?? 0);
            $data['food_id'] = $resultData['food_id'] ?? '';
            $data['mult'] = (int) ($resultData['mult'] ?? 0);
        }

        return response()->json(['ok' => true, 'data' => $data]);
    }

    /** @return array{hands:array<string,list<array{rank:int,suit:string}>>,results:array<string,array{type:int,score:list<int>}>,winner:string} */
    private function dealTeenPatti(): array
    {
        $deck = [];
        foreach (['S', 'H', 'D', 'C'] as $suit) {
            for ($rank = 2; $rank <= 14; $rank++) {
                $deck[] = ['rank' => $rank, 'suit' => $suit];
            }
        }
        for ($i = count($deck) - 1; $i > 0; $i--) {
            $j = random_int(0, $i);
            [$deck[$i], $deck[$j]] = [$deck[$j], $deck[$i]];
        }

        $hands = [
            'A' => array_slice($deck, 0, 3),
            'B' => array_slice($deck, 3, 3),
            'C' => array_slice($deck, 6, 3),
        ];
        $results = [];
        foreach (self::SEATS as $seat) {
            $results[$seat] = $this->evaluateTeenPatti($hands[$seat]);
        }

        $winner = 'A';
        foreach (['B', 'C'] as $seat) {
            $cmp = $this->compareScores($results[$seat]['score'], $results[$winner]['score']);
            if ($cmp > 0 || ($cmp === 0 && $this->topSuitValue($hands[$seat]) > $this->topSuitValue($hands[$winner]))) {
                $winner = $seat;
            }
        }

        return ['hands' => $hands, 'results' => $results, 'winner' => $winner];
    }

    /** @param list<array{rank:int,suit:string}> $cards @return array{type:int,score:list<int>} */
    private function evaluateTeenPatti(array $cards): array
    {
        $ranks = array_map(static fn (array $c): int => (int) $c['rank'], $cards);
        rsort($ranks);
        [$r0, $r1, $r2] = $ranks;
        $flush = $cards[0]['suit'] === $cards[1]['suit'] && $cards[1]['suit'] === $cards[2]['suit'];

        $seqValue = 0;
        if ($r0 === 14 && $r1 === 3 && $r2 === 2) {
            $seqValue = 14;
        } elseif ($r0 - 1 === $r1 && $r1 - 1 === $r2) {
            $seqValue = $r0 === 14 ? 15 : $r0;
        }

        if ($r0 === $r2) {
            return ['type' => 5, 'score' => [5, $r0]];
        }
        if ($seqValue) {
            $type = $flush ? 4 : 3;
            return ['type' => $type, 'score' => [$type, $seqValue]];
        }
        if ($flush) {
            return ['type' => 2, 'score' => [2, $r0, $r1, $r2]];
        }
        if ($r0 === $r1 || $r1 === $r2) {
            $kicker = $r0 === $r1 ? $r2 : $r0;
            return ['type' => 1, 'score' => [1, $r1, $kicker]];
        }

        return ['type' => 0, 'score' => [0, $r0, $r1, $r2]];
    }

    private function compareScores(array $a, array $b): int
    {
        $len = max(count($a), count($b));
        for ($i = 0; $i < $len; $i++) {
            $d = (int) ($a[$i] ?? 0) - (int) ($b[$i] ?? 0);
            if ($d !== 0) {
                return $d;
            }
        }

        return 0;
    }

    /** @param list<array{rank:int,suit:string}> $cards */
    private function topSuitValue(array $cards): int
    {
        $suitOrder = ['S' => 4, 'H' => 3, 'D' => 2, 'C' => 1];
        usort($cards, static function (array $x, array $y) use ($suitOrder): int {
            return ($y['rank'] <=> $x['rank']) ?: ($suitOrder[$y['suit']] <=> $suitOrder[$x['suit']]);
        });

        return $suitOrder[$cards[0]['suit']] ?? 0;
    }

    /** @return array{winner:int,food_id:string,mult:int} */
    private function spinFoodWheel(): array
    {
        $total = array_sum(array_column(self::FOODS, 'weight'));
        $roll = random_int(0, $total - 1);
        $winner = count(self::FOODS) - 1;
        foreach (self::FOODS as $i => $food) {
            $roll -= (int) $food['weight'];
            if ($roll < 0) {
                $winner = $i;
                break;
            }
        }
        $food = self::FOODS[$winner];

        return ['winner' => $winner, 'food_id' => $food['id'], 'mult' => $food['mult']];
    }

    private function fail(string $message, int $status = 422): JsonResponse
    {
        return response()->json(['ok' => false, 'message' => $message], $status);
    }

    private function noSession(): JsonResponse
    {
        return response()->json([
            'ok' => false,
            'message' => 'Sesi tidak valid. Buka game dari aplikasi.',
        ], 401);
    }
}
