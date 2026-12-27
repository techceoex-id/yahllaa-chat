<?php

namespace Modules\Events\Tests\Feature;

use Carbon\Carbon;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Support\Facades\DB;
use Modules\Events\Entities\WeeklyStar;
use Modules\Events\Support\EventHubWindows;
use Modules\Events\Support\SundayStart;
use Modules\Events\Tests\Support\RunsOnAnotherServerClock;
use Tests\TestCase;

/**
 * One clock for every day and week. The day starts at 00:00 GMT and the event week runs from Sunday 00:00 GMT to Saturday, with no
 * setting; a server whose APP_TIMEZONE is Dubai or New York counts the same rounds as one on GMT. Real rows, the real scopes, on both clocks:
 *  - Saturday 23:30 GMT is already Sunday in Dubai and Sunday 00:00 GMT is still Saturday evening in New York, so a clock that follows the server moves the
 *    round by a day in one of them.
 */
class EventsCountTheGmtWeekTest extends TestCase
{
    use DatabaseTransactions, RunsOnAnotherServerClock;

    protected function setUp(): void
    {
        parent::setUp();
        DB::table('weekly_stars')->delete();
    }

    protected function tearDown(): void
    {
        $this->restoreServerClock();
        parent::tearDown();
    }

    private function star(string $start, string $end): void
    {
        DB::table('weekly_stars')->insert(['type' => 'weekly_star', 'start_date' => $start, 'end_date' => $end, 'created_at' => now(), 'updated_at' => now()]);
    }

    /** @return list<string> the start dates of the rounds that are on, the newest first */
    private function current(): array
    {
        return WeeklyStar::weeklyStar()->currentEvent()->newestFirst()->get()->map(fn ($r) => substr($r->start_date, 0, 10))->all();
    }

    public function test_the_round_that_ends_on_a_sunday_is_on_until_that_sunday_starts_at_gmt_and_the_next_round_opens_with_it(): void
    {
        $this->star('2026-11-22', '2026-11-29');
        $this->star('2026-11-29', '2026-12-06');

        foreach ($this->serverClocks() as $clock) {
            $this->serverClockIs($clock);

            $this->itIsGmt('2026-11-28 23:30:00'); // the Saturday for everybody on GMT
            $this->assertSame(['2026-11-22'], $this->current(), "{$clock}: the new round is not on yet");

            $this->itIsGmt('2026-11-29 00:00:00'); // the Sunday has started
            $this->assertSame(['2026-11-29', '2026-11-22'], $this->current(), "{$clock}: the new round is on, the old one is on its last day");

            $this->itIsGmt('2026-12-05 23:59:59'); // the last second of the Saturday
            $this->assertSame(['2026-11-29'], $this->current(), "{$clock}: the old round is over, the new one is on");
        }
    }

    public function test_the_round_the_hub_shows_runs_from_sunday_00_gmt_to_the_start_of_the_next_sunday(): void
    {
        $this->star('2026-11-29', '2026-12-06');

        foreach ($this->serverClocks() as $clock) {
            $this->serverClockIs($clock);
            $this->itIsGmt('2026-12-02 12:00:00');

            $window = EventHubWindows::weeklyStars('weekly_star');

            $this->assertNotNull($window, $clock);
            $this->assertSame('2026-11-29 00:00:00', $window['starts_at']->copy()->utc()->toDateTimeString(), "{$clock}: it starts on the Sunday at 00:00 GMT");
            $this->assertSame(Carbon::SUNDAY, $window['starts_at']->copy()->utc()->dayOfWeek, $clock);
            $this->assertSame('2026-12-06 00:00:00', $window['ends_at']->copy()->utc()->toDateTimeString(), "{$clock}: the Saturday is its last day");
            $this->assertSame(Carbon::SATURDAY, $window['ends_at']->copy()->utc()->subSecond()->dayOfWeek, $clock);
        }
    }

    public function test_the_month_of_the_charge_king_is_the_gmt_month(): void
    {
        $this->serverClockIs('Asia/Dubai');
        $this->itIsGmt('2026-11-30 23:30:00'); // already the 1st of December in Dubai
        $month = EventHubWindows::thisMonth();
        $this->assertSame('2026-11-01 00:00:00', $month['starts_at']->copy()->utc()->toDateTimeString());
        $this->assertSame('2026-11-30 23:59:59', $month['ends_at']->copy()->utc()->toDateTimeString());

        $this->serverClockIs('America/New_York');
        $this->itIsGmt('2026-12-01 00:30:00'); // still the 30th of November in New York
        $month = EventHubWindows::thisMonth();
        $this->assertSame('2026-12-01 00:00:00', $month['starts_at']->copy()->utc()->toDateTimeString());
        $this->assertSame('2026-12-31 23:59:59', $month['ends_at']->copy()->utc()->toDateTimeString());
    }

    public function test_the_sunday_a_round_starts_on_is_the_one_of_the_gmt_date(): void
    {
        $this->serverClockIs('America/New_York');

        // Thursday: the next Sunday, at 00:00 GMT
        $sunday = SundayStart::onOrAfter('2026-11-26');
        $this->assertSame('2026-11-29 00:00:00', $sunday->copy()->utc()->toDateTimeString());
        $this->assertSame(Carbon::SUNDAY, $sunday->copy()->utc()->dayOfWeek);

        // Sunday 20:00 in New York is Monday 01:00 GMT: its date is the Monday, so the round after it starts on the Sunday after
        $this->assertSame('2026-12-06', SundayStart::onOrAfter(Carbon::parse('2026-11-29 20:00:00', 'America/New_York'))->toDateString());
        // Sunday 22:00 GMT is already Monday in Dubai, and on GMT it is still the Sunday: the round starts on that very Sunday
        $this->serverClockIs('Asia/Dubai');
        $this->assertSame('2026-11-29', SundayStart::onOrAfter(Carbon::parse('2026-11-29 22:00:00', 'UTC'))->toDateString());
    }
}
