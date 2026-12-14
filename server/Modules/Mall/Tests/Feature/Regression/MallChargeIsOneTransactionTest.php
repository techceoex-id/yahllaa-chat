<?php

namespace Modules\Mall\Tests\Feature\Regression;

use App\Models\User;
use Illuminate\Support\Facades\DB;
use Modules\Mall\Services\MallService;
use Tests\Feature\Regression\RegressionTestCase;

/**
 * A pack bought (or extended) and then not paid for: the grant and the charge are one transaction (the seam kills the
 * request right before the coin
 * debit).
 */
class MallChargeIsOneTransactionTest extends RegressionTestCase
{
    use \Modules\Mall\Tests\Support\OpensTheWallet;

    protected function setUp(): void
    {
        parent::setUp();
    }

    // ---------------------------------------------------------------- seam

    /**
     * Kill the request immediately BEFORE the first statement whose SQL contains
     * $sqlNeedle. One-shot: it disarms itself the moment it fires.
     *
     * beforeExecuting() runs inside Connection::run(), before the PDO call, so
     * the trapped statement never executes while everything ahead of it already
     * has. That is exactly the shape of a real mid-flight death.
     */
    private bool $trapFired = false;

    private string $trapNeedle = '';

    private function dieBefore(string $sqlNeedle): void
    {
        $this->trapFired  = false;
        $this->trapNeedle = $sqlNeedle;

        DB::connection()->beforeExecuting(function ($query) use ($sqlNeedle) {
            if (!$this->trapFired && str_contains($query, $sqlNeedle)) {
                $this->trapFired = true;

                throw new \RuntimeException('QA: the request died immediately before: ' . $sqlNeedle);
            }
        });
    }

    /**
     * For the paths that swallow their own exception: a green "nothing was
     * delivered and nothing was charged" is worth nothing unless the statement
     * the trap guards was actually reached.
     */
    private function assertTrapFired(): void
    {
        $this->assertTrue(
            $this->trapFired,
            'The seam never fired on `' . $this->trapNeedle . '`: the call returned before the '
            . 'charge, so this test proved nothing about the transaction.'
        );
    }

    /** @return \Throwable|null whatever the call died with, or null if it returned */
    private function catchIt(callable $call): ?\Throwable
    {
        try {
            $call();
        } catch (\Throwable $e) {
            return $e;
        }

        return null;
    }

    private function coins(User $user): int
    {
        return (int) DB::table('users')->where('id', $user->id)->value('coin_balance');
    }

    private function ware(int $price, int $expire = 30): int
    {
        return (int) DB::table('wares')->insertGetId([
            'name'       => 'QA-TXN-WARE',
            'type'       => 5,
            'get_type'   => 4,
            'enable'     => 1,
            'price'      => $price,
            'expire'     => $expire,
            'num'        => 1,
            'exp'        => 0,
            'level'      => 0,
            'created_at' => now(),
            'updated_at' => now(),
        ]);
    }

    /** Extending a pack the buyer already owns, killed on the charge: the item must not be handed over for free. */
    #[\PHPUnit\Framework\Attributes\Group('needs:Wallet')]
    public function test_extending_a_pack_that_dies_on_the_charge_does_not_extend_it(): void
    {
        $this->openTheWallet();
        $buyer  = $this->makeUser(['coin_balance' => 100000]);
        $wareId = $this->ware(price: 700, expire: 30);

        $expireAt = now()->addDays(10)->timestamp;
        $packId   = (int) DB::table('packs')->insertGetId([
            'user_id'    => $buyer->id,
            'type'       => 5,
            'get_type'   => 4,
            'target_id'  => $wareId,
            'num'        => 1,
            'expire'     => $expireAt,
            'price'      => 700,
            'is_read'    => 1,
            'use_num'    => 1,
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        // The coin debit inside service(): the charge is a conditional raw UPDATE
        // (UserRepository::decrementUserCoins), and nothing else in this path emits it.
        $this->dieBefore('coin_balance = COALESCE(coin_balance, 0) -');

        $this->catchIt(fn () => app(MallService::class)->buyWares($buyer, $wareId, 2));

        // buyWares() catches its own exception and returns a 400 body, so catchIt() is null here even when the
        // request died where it was meant to. It also
        // returns early, before any money, on item-not-found, the VIP gate and insufficient balance: if the fixture
        // stops being purchasable every assertion
        // below would pass for nothing. Assert the trap fired.
        $this->assertTrapFired();

        $this->assertSame(
            $expireAt,
            (int) DB::table('packs')->where('id', $packId)->value('expire'),
            'The pack must not have been extended by a purchase that was never paid for.'
        );

        $this->assertSame(
            1,
            (int) DB::table('packs')->where('id', $packId)->value('num'),
            'The quantity must not have grown either.'
        );

        $this->assertSame(100000, $this->coins($buyer), 'And no coins moved, correctly - the charge is what failed.');
    }

    /** The other branch of the same purchase: a buyer who does not already own the item. */
    #[\PHPUnit\Framework\Attributes\Group('needs:Wallet')]
    public function test_a_first_pack_purchase_that_dies_on_the_charge_creates_no_pack(): void
    {
        $this->openTheWallet();
        $buyer  = $this->makeUser(['coin_balance' => 100000]);
        $wareId = $this->ware(price: 1500, expire: 30);

        $this->dieBefore('coin_balance = COALESCE(coin_balance, 0) -');

        $this->catchIt(fn () => app(MallService::class)->buyWares($buyer, $wareId, 1));

        $this->assertTrapFired();

        $this->assertSame(
            0,
            (int) DB::table('packs')->where('user_id', $buyer->id)->where('target_id', $wareId)->count(),
            'A pack that was never paid for must not exist.'
        );

        $this->assertSame(100000, $this->coins($buyer), 'No coins moved.');
    }
}
