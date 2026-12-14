<?php

namespace Modules\Mall\Tests\Support;

use App\Support\FeatureCalls;

/**
 * The three wallet calls the store pays through, answered from a balance the test keeps in memory (giveCoins / coinsOf), for a test that buys
 * with the wallet feature not installed. The balance is not read from `users`: the column users.coin_balance is the wallet's, and a test of the
 * store alone has no such column.
 */
trait FakesTheWallet
{
    /** @var array<int, int> user id => coins */
    private static array $fakeCoins = [];

    /** @param int|object $user */
    protected function giveCoins($user, int $coins): void
    {
        self::$fakeCoins[is_object($user) ? $user->id : $user] = $coins;
    }

    /** @param int|object $user */
    protected function coinsOf($user): int
    {
        return self::$fakeCoins[is_object($user) ? $user->id : $user] ?? 0;
    }

    protected function fakeWallet(): void
    {
        FeatureCalls::flush();
        // the registry is static: the next test's app boots the real wallet, which must not meet this one's fakes
        $this->beforeApplicationDestroyed(function () {
            FeatureCalls::flush();
            self::$fakeCoins = [];
        });
        FeatureCalls::register('wallet.coin_balance', 'mall', fn ($user) => $this->coinsOf($user));
        FeatureCalls::register('wallet.charge_coins', 'mall', function ($user, int $amount, string $reason, string $key, ?string $itemName = null) {
            if ($this->coinsOf($user) < $amount) {
                return null;
            }
            $this->giveCoins($user, $this->coinsOf($user) - $amount);

            return ['balance' => $this->coinsOf($user), 'ledger_id' => 7, 'replayed' => false];
        });
        FeatureCalls::register('wallet.insufficient_response', 'mall', fn (int $required, int $available) => response()->json(['success' => false, 'required' => $required, 'available' => $available], 407));
    }
}
