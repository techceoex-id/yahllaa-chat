<?php

namespace Modules\Mall\Tests\Feature\Regression;

use Illuminate\Support\Facades\DB;
use Tests\TestCase;

/**
 * Two purchases of the seats card by the same user at the same instant (a real race: two PHP processes against
 * committed rows,
 * Modules/Mall/Tests/Support/Scripts/cp_card_race.php). The card is read under lock after the debit, always:
 * otherwise two first purchases each create
 * a card, and readers take only the first. Every purchase that answered 200 must be in the one card, exactly once.
 */
class SeatsCardRaceTest extends TestCase
{
    use \Modules\Mall\Tests\Support\RequiresFeatures;


    private function race(string $scenario, int $iterations = 3): array
    {
        if (DB::connection()->getDriverName() !== 'mysql') {
            $this->fail('A real race needs MySQL row locks.');
        }

        $process = proc_open(
            [PHP_BINARY, base_path('Modules/Mall/Tests/Support/Scripts/cp_card_race.php'), 'drive', (string) $iterations, $scenario],
            [1 => ['pipe', 'w'], 2 => ['pipe', 'w']],
            $pipes,
            base_path(),
            array_merge(getenv(), ['APP_ENV' => 'testing'])
        );
        $this->assertIsResource($process);
        $stdout = stream_get_contents($pipes[1]);
        $stderr = stream_get_contents($pipes[2]);
        proc_close($process);

        $lines = array_values(array_filter(array_map('trim', explode("\n", $stdout))));
        $decoded = json_decode((string) end($lines), true);
        $this->assertIsArray($decoded, "the race driver printed no result:\n" . substr($stdout . $stderr, 0, 600));

        return $decoded;
    }

    private function succeeded(array $iteration): int
    {
        return count(array_filter($iteration['workers'], fn ($w) => (json_decode($w, true)['status'] ?? null) === 200));
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:Wallet')]
    public function test_two_first_purchases_at_once_are_one_card_holding_both(): void
    {
        $this->requireFeatures('Wallet');
        foreach ($this->race('first') as $n => $it) {
            $this->assertSame(2, $this->succeeded($it), "run {$n}: both purchases had the coins and the room: " . json_encode($it));
            $this->assertSame(1, $it['packs'], "run {$n}: two purchases, two cards: " . json_encode($it));
            $this->assertSame(200, $it['paid'], "run {$n}: " . json_encode($it));
            $this->assertSame(6, $it['use_num'], "run {$n}: two payments of 3 seats: " . json_encode($it));
            $this->assertEqualsWithDelta(60, $it['days_left'], 0.01, "run {$n}: two payments of 30 days: " . json_encode($it));
            $this->assertSame(2, $it['log_rows'], "run {$n}: a ledger row for each: " . json_encode($it));
        }
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:Wallet')]
    public function test_two_renewals_at_once_both_extend_the_card(): void
    {
        $this->requireFeatures('Wallet');
        foreach ($this->race('running') as $n => $it) {
            $this->assertSame(2, $this->succeeded($it), "run {$n}: " . json_encode($it));
            $this->assertSame(1, $it['packs'], "run {$n}: " . json_encode($it));
            $this->assertSame(200, $it['paid'], "run {$n}: " . json_encode($it));
            $this->assertSame(9, $it['use_num'], "run {$n}: " . json_encode($it));
            $this->assertEqualsWithDelta(60, $it['days_left'], 0.01, "run {$n}: " . json_encode($it));
            $this->assertSame(2, $it['log_rows'], "run {$n}: " . json_encode($it));
        }
    }

    // The users-row lock of a purchase serialises purchases of the same user, but a reward (a prize handed over by a
    // job) takes no lock on that row: only the lock on the card itself makes the two add up.
    #[\PHPUnit\Framework\Attributes\Group('needs:Wallet')]
    public function test_a_reward_and_a_purchase_at_once_both_land_in_the_card(): void
    {
        $this->requireFeatures('Wallet');
        foreach ($this->race('reward_running') as $n => $it) {
            $this->assertSame(2, $this->succeeded($it), "run {$n}: " . json_encode($it));
            $this->assertSame(1, $it['packs'], "run {$n}: " . json_encode($it));
            $this->assertSame(100, $it['paid'], "run {$n}: only the purchase is paid: " . json_encode($it));
            $this->assertSame(9, $it['use_num'], "run {$n}: 3 held + 3 bought + 3 rewarded: " . json_encode($it));
            $this->assertEqualsWithDelta(60, $it['days_left'], 0.01, "run {$n}: 30 bought + 30 rewarded: " . json_encode($it));
        }
    }
}
