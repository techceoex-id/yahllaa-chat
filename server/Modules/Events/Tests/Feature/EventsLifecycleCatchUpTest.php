<?php

namespace Modules\Events\Tests\Feature;

use Carbon\Carbon;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\DB;
use PHPUnit\Framework\Attributes\Group;

/**
 * Lifecycle of the weekly star; what happens to the weeks a server missed is tested in each add-on.
 *
 * Code under test:
 *   Modules/EventWeeklyStar/Console/WeeklyStarUpdate.php
 *
 * Acceptance criteria:
 *  - Normal rollover: when a round ends, the next round is created once with
 *    start = previous end, end = start + 1 week, and gifts/rewards are copied.
 *  - Idempotent rollover: running the update command twice creates no
 *    duplicate rounds.
 */
class EventsLifecycleCatchUpTest extends EventsQaTestCase
{
    /** the rounds run Sunday to Saturday: these cases count in whole weeks from today, so today is a Sunday (the other days are in WeeklyRoundsOpenOnSundayTest) */
    protected function setUp(): void
    {
        parent::setUp();
        Carbon::setTestNow(Carbon::parse('2026-11-29 09:00:00'));
    }

    protected function tearDown(): void
    {
        Carbon::setTestNow();
        parent::tearDown();
    }

    // ---------------------------------------------------------------- weekly

    private function seedWeeklyStar(string $start, string $end, array $giftIds = [], array $rewards = []): int
    {
        $id = DB::table('weekly_stars')->insertGetId([
            'start_date' => $start, 'end_date' => $end, 'type' => 'weekly_star',
            'created_at' => now(), 'updated_at' => now(),
        ]);
        foreach ($giftIds as $g) {
            DB::table('weekly_star_gifts')->insert(['weekly_star_id' => $id, 'gift_id' => $g]);
        }
        foreach ($rewards as [$level, $coins]) {
            DB::table('rewards')->insert([
                'weekly_star_id' => $id, 'type' => 'coins', 'level' => $level,
                'target' => (string) $coins, 'expire' => 7,
                'created_at' => now(), 'updated_at' => now(),
            ]);
        }

        return $id;
    }

    #[Group('needs:EventWeeklyStar')]
    #[Group('needs:Gifts')]
    public function test_2_1_weekly_rollover_creates_next_round_with_gifts_and_rewards(): void
    {
        $g1 = $this->insertGift(10);
        $g2 = $this->insertGift(20);
        $today = Carbon::now()->toDateString();
        $this->seedWeeklyStar(Carbon::now()->subWeek()->toDateString(), $today, [$g1, $g2], [[1, 100], [2, 50]]);

        Artisan::call('weekly-star-update');

        $next = DB::table('weekly_stars')->where('type', 'weekly_star')
            ->whereDate('start_date', $today)->first();
        $this->assertNotNull($next, 'a new round starting today must exist');
        $this->assertSame(
            Carbon::parse($today)->addWeek()->toDateString(),
            Carbon::parse($next->end_date)->toDateString(),
            'new round must span exactly one week'
        );

        $gifts = DB::table('weekly_star_gifts')->where('weekly_star_id', $next->id)->pluck('gift_id');
        $this->assertEqualsCanonicalizing([$g1, $g2], $gifts->map(fn ($g) => (int) $g)->all(), 'gifts must be copied');

        $rewards = DB::table('rewards')->where('weekly_star_id', $next->id)->get();
        $this->assertCount(2, $rewards, 'rewards must be copied');
        $this->assertEqualsCanonicalizing([100, 50], $rewards->pluck('target')->map(fn ($t) => (int) $t)->all());
    }

    #[Group('needs:EventWeeklyStar')]
    #[Group('needs:Gifts')]
    public function test_2_2_weekly_rollover_is_idempotent(): void
    {
        $g1 = $this->insertGift(10);
        $today = Carbon::now()->toDateString();
        $this->seedWeeklyStar(Carbon::now()->subWeek()->toDateString(), $today, [$g1], [[1, 100]]);

        Artisan::call('weekly-star-update');
        Artisan::call('weekly-star-update');
        Artisan::call('weekly-star-update');

        $this->assertSame(
            1,
            DB::table('weekly_stars')->where('type', 'weekly_star')->whereDate('start_date', $today)->count(),
            'no duplicate round for the same start date'
        );
    }
}
