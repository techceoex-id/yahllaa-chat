<?php

namespace App\MiniGame;

/**
 * Mesin Bikini Wild Rush, salinan aturan dari server bawaan paket game
 * (WILD=11, SCATTER=10, 25 payline). Hasil putaran ditentukan di sini,
 * jadi pemain tidak bisa mengubah hasil dari HP.
 */
class BikiniEngine
{
    public const WILD = 11;
    public const SCATTER = 10;
    public const BETS = [20, 50, 100, 200, 500, 1000, 2000, 5000];

    private const PAYLINES = [
        [0, 0, 0, 0, 0], [1, 1, 1, 1, 1], [2, 2, 2, 2, 2], [3, 3, 3, 3, 3],
        [0, 1, 2, 1, 0], [3, 2, 1, 2, 3], [1, 0, 1, 0, 1], [2, 3, 2, 3, 2],
        [0, 0, 1, 0, 0], [3, 3, 2, 3, 3], [1, 1, 0, 1, 1], [2, 2, 3, 2, 2],
        [0, 1, 1, 1, 0], [3, 2, 2, 2, 3], [1, 2, 2, 2, 1], [2, 1, 1, 1, 2],
        [0, 1, 2, 3, 3], [3, 2, 1, 0, 0], [0, 0, 1, 2, 3], [3, 3, 2, 1, 0],
        [1, 0, 0, 0, 1], [2, 3, 3, 3, 2], [0, 2, 0, 2, 0], [3, 1, 3, 1, 3],
        [1, 2, 1, 2, 1],
    ];

    private const PAYTABLE = [
        [4, 12, 40], [4, 12, 40], [3, 10, 30], [3, 10, 30], [3, 8, 25],
        [12, 40, 120], [10, 30, 100], [8, 25, 80], [6, 20, 60], [5, 15, 50],
        [0, 0, 0], [20, 80, 200],
    ];

    public static function freeSpinAward(int $scatters): int
    {
        return $scatters >= 5 ? 20 : ($scatters === 4 ? 12 : ($scatters === 3 ? 8 : 0));
    }

    /** Menilai papan 5 kolom x 4 baris. */
    public static function evaluate(array $board, int $bet): array
    {
        $active = [];
        foreach ($board as $i => $reel) {
            if (count($reel) === 4 && count(array_unique($reel)) === 1 && $reel[0] === self::WILD) {
                $active[] = $i;
            }
        }
        $multiplier = 1;
        foreach ($active as $col) {
            $multiplier *= ($col + 1);
        }

        $lines = [];
        $win = 0;
        foreach (self::PAYLINES as $lineIdx => $route) {
            $seq = [];
            foreach ($route as $col => $row) {
                $seq[] = $board[$col][$row] ?? null;
            }
            $bestAmount = 0;
            $bestCount = 0;
            for ($sym = 0; $sym <= self::WILD; $sym++) {
                if ($sym === self::SCATTER) continue;
                $count = 0;
                foreach ($seq as $item) {
                    if ($item === $sym || $item === self::WILD) {
                        $count++;
                    } else {
                        break;
                    }
                }
                if ($count < 3) continue;
                $amount = (int) round((self::PAYTABLE[$sym][$count - 3] ?? 0) * $bet / 25 * $multiplier);
                if ($amount > $bestAmount) {
                    $bestAmount = $amount;
                    $bestCount = $count;
                }
            }
            if ($bestAmount > 0) {
                $lines[] = ['line' => $lineIdx, 'amount' => $bestAmount, 'count' => $bestCount];
                $win += $bestAmount;
            }
        }

        $scatters = 0;
        foreach ($board as $reel) {
            if (in_array(self::SCATTER, $reel, true)) $scatters++;
        }

        return [
            'win' => $win,
            'lines' => $lines,
            'multiplier' => $multiplier,
            'active' => $active,
            'scatters' => $scatters,
            'awarded' => self::freeSpinAward($scatters),
        ];
    }

    public static function generate(bool $free): array
    {
        $board = [];
        for ($col = 0; $col < 5; $col++) {
            $reel = [null, null, null, null];
            // Wild stack seperti game aslinya: saat free spin jauh lebih sering muncul wild panjang/full reel.
            $wildChance = $free ? 650 : 120;
            if (random_int(1, 1000) <= $wildChance) {
                $len = random_int(1, 4);
                $start = random_int(0, 4 - $len);
                for ($row = $start; $row < $start + $len; $row++) {
                    $reel[$row] = self::WILD;
                }
            }
            for ($row = 0; $row < 4; $row++) {
                if ($reel[$row] !== null) {
                    continue;
                }
                $roll = random_int(1, 100);
                if ($roll <= 20) {
                    $reel[$row] = 0;
                } elseif ($roll <= 40) {
                    $reel[$row] = 1;
                } elseif ($roll <= 60) {
                    $reel[$row] = 2;
                } elseif ($roll <= 78) {
                    $reel[$row] = 3;
                } elseif ($roll <= 94) {
                    $reel[$row] = 4;
                } elseif ($roll <= 97) {
                    $reel[$row] = 5;
                } elseif ($roll <= 98) {
                    $reel[$row] = 6;
                } elseif ($roll <= 99) {
                    $reel[$row] = 7;
                } elseif ($roll <= 100) {
                    $reel[$row] = 8;
                } else {
                    $reel[$row] = 9;
                }
            }
            if (random_int(1, 1000) <= ($free ? 70 : 110)) {
                $reel[random_int(0, 3)] = self::SCATTER;
            }
            $board[] = $reel;
        }
        return $board;
    }
    /**
     * Papan JP: satu payline lurus berisi simbol bayaran tinggi, dengan kolom
     * penuh WILD untuk pengali, disusun agar hasilnya mendekati kelipatan target.
     */
    public static function craftJackpot(int $stake, float $tier): array
    {
        $board = self::generate(false);
        $symbols = [0, 1, 5, 6, 7];
        $sym = $symbols[array_rand($symbols)];

        $combos = [
            [], [0], [1], [2], [3], [4],
            [0, 1], [1, 2], [2, 3], [3, 4],
            [0, 1, 2], [1, 2, 3], [2, 3, 4],
            [0, 1, 2, 3], [1, 2, 3, 4], [0, 1, 2, 3, 4],
        ];

        $best = null;
        foreach ($combos as $cols) {
            $m = 1;
            foreach ($cols as $c) {
                $m *= ($c + 1);
            }
            $amount = self::PAYTABLE[$sym][2] * max(1, $stake) / 25 * $m;
            $ratio = $amount / max(1, $stake);
            $score = abs($ratio - $tier);
            if ($best === null || $score < $best['score']) {
                $best = ['score' => $score, 'cols' => $cols];
            }
        }

        $out = [];
        for ($col = 0; $col < 5; $col++) {
            $reel = $board[$col];
            if (in_array($col, $best['cols'], true)) {
                $reel = array_fill(0, 4, self::WILD);
            } else {
                $reel[0] = $sym;
            }
            $out[] = $reel;
        }
        return $out;
    }

    /** Peluang JP per putaran dari angka rate: 75 jarang sekali, 95 sedikit lebih sering. */
    public static function jackpotChance(float $rate): float
    {
        $r = max(70.0, min(99.0, $rate));
        return max(0.0001, (($r - 74) ** 2) / 400000);
    }

    /**
     * Satu putaran. $state berisi free_spins/free_bet, $drift adalah selisih
     * rasio bayar berjalan terhadap rate supaya hasil jangka panjang mendekati rate.
     */
    public static function spin(array $state, int $bet, float $rate, float $drift): array
    {
        $free = ($state['free_spins'] ?? 0) > 0;
        $stake = $free ? (int) ($state['free_bet'] ?: $bet) : $bet;
        $wantJp = (random_int(1, 100000) / 100000) < self::jackpotChance($rate);
        if ($wantJp) {
            $roll = random_int(1, 100);
            $tier = $roll <= 8 ? 15.0 : ($roll <= 55 ? 25.0 : 45.0);
            $board = self::craftJackpot($stake, $tier);
            $result = self::evaluate($board, $stake);
        } else {
            // Target bayaran per putaran: lebih banyak menang kecil, sesekali menang besar.
            $roll = random_int(1, 1000);
            if ($free) {
                // Saat free spin/scatter: sesekali BIG WIN (>=30x bet) seperti game aslinya.
                if ($roll <= 80) {
                    $target = 0.0;
                } elseif ($roll <= 650) {
                    $target = random_int(30, 180) / 100;
                } elseif ($roll <= 880) {
                    $target = random_int(180, 400) / 100;
                } elseif ($roll <= 955) {
                    $target = random_int(400, 900) / 100;
                } else {
                    $target = random_int(3000, 7000) / 100;
                }
            } elseif ($roll <= 260) {
                $target = 0.0;
            } elseif ($roll <= 810) {
                $target = random_int(25, 135) / 100;
            } elseif ($roll <= 975) {
                $target = random_int(135, 270) / 100;
            } elseif ($roll <= 996) {
                $target = random_int(270, 480) / 100;
            } else {
                $target = random_int(480, 750) / 100;
            }
            $target *= 0.74;
            // Selisih pembayaran berjalan hanya menggeser target sedikit, bukan mengunci ke 0.
            $drift = max(-0.10, min(0.10, $drift));
            $scale = ($rate / 90.0) * (1.0 - $drift * 0.8);
            $scale = max(0.55, min(1.5, $scale));
            $target *= $scale;
            if ($free && $target >= 20.0) {
                $target = max(32.0, $target);
            }

            $best = null;
            for ($i = 0; $i < 28; $i++) {
                $b = self::generate($free);
                $res = self::evaluate($b, $stake);
                $ratio = $stake > 0 ? ($res['win'] / $stake) : 0.0;
                $score = abs($ratio - $target);
                if ($best === null || $score < $best['score']) {
                    $best = ['score' => $score, 'board' => $b, 'res' => $res];
                }
            }
            $board = $best['board'];
            $result = $best['res'];
        }
        $win = (int) $result['win'];
        $balanceDelta = $win - ($free ? 0 : $stake);
        $freeSpins = (int) ($state['free_spins'] ?? 0) - ($free ? 1 : 0) + (int) $result['awarded'];
        $freeBet = ($result['awarded'] > 0 && !$free) ? $stake : (int) ($state['free_bet'] ?? 0);
        return [
            'board' => $board,
            'win' => $win,
            'stake' => $free ? 0 : $stake,
            'delta' => $balanceDelta,
            'free_spins' => max(0, $freeSpins),
            'free_bet' => $freeBet,
            'detail' => $result,
        ];
    }
}
