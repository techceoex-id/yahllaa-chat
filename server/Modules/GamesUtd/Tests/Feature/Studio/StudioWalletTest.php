<?php

namespace Modules\GamesUtd\Tests\Feature\Studio;

use App\Models\AdminNotification;
use App\Models\AppFeature;
use App\Models\User;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Modules\GamesUtd\Entities\StudioFlow;
use Modules\GamesUtd\Services\Studio\StudioOutcome;
use Modules\GamesUtd\Services\Studio\StudioWallet;
use Tests\TestCase;

/**
 * The wallet of a provider studio: a bet never takes the balance below zero, a win needs a bet before it in the
 * session, a repeat of a win inside three seconds adds once, a win above the limits is held and never refused, the
 * calls a minute are capped, and every call is a line in f_games_utd__wave_flows.
 */
class StudioWalletTest extends TestCase
{
    /** The studio-wide limits are out of the way here; the tests of the whole studio set their own. */
    private const CAPS = [
        'max_single_win' => 1_000_000, 'max_net_win_per_day' => 3_000_000, 'rate_per_minute' => 120, 'win_without_bet_minutes' => 10,
        'studio_hold_hour' => 1_000_000_000_000, 'studio_block_hour' => 1_000_000_000_000, 'studio_hold_day' => 1_000_000_000_000, 'studio_block_day' => 1_000_000_000_000,
    ];

    /** A studio number no other test writes to, so its totals start from nothing. */
    private const STUDIO = 41;

    /** @var int[] */
    private array $userIds = [];

    private int $nextSession = 7_000_000;

    private ?int $gamesWas = null;

    protected function setUp(): void
    {
        parent::setUp();
        Cache::flush();
        $this->gamesWas = AppFeature::query()->where('slug', 'games')->value('status');
        $this->switchGames(true);
    }

    protected function tearDown(): void
    {
        if ($this->gamesWas !== null) {
            $this->switchGames($this->gamesWas === 1);
        }
        if ($this->userIds) {
            DB::table('f_games_utd__wave_flows')->whereIn('user_id', $this->userIds)->delete();
            DB::table('user_coin_logs')->whereIn('user_id', $this->userIds)->delete();
            DB::table('users')->whereIn('id', $this->userIds)->delete();
        }
        Cache::flush();
        parent::tearDown();
    }

    private function switchGames(bool $open): void
    {
        AppFeature::query()->updateOrCreate(['slug' => 'games'], ['status' => $open ? 1 : 0, 'name' => 'games']);
        Cache::forget('app_feature_status_games');
        \App\Support\FeatureSwitch::flush();
    }

    private function player(int $coins = 1000): User
    {
        $u = User::factory()->create();
        DB::table('users')->where('id', $u->id)->update(['coin_balance' => $coins]);
        $this->userIds[] = $u->id;

        return $u;
    }

    private function newSession(): int
    {
        return ++$this->nextSession;
    }

    private function submit(User $u, int $session, mixed $amount, mixed $type, array $caps = [], int $studio = 2): StudioOutcome
    {
        return app(StudioWallet::class)->submit($studio, $u->id, $session, $amount, $type, $caps + self::CAPS, '1.2.3.4');
    }

    private function balance(User $u): int
    {
        return (int) DB::table('users')->where('id', $u->id)->value('coin_balance');
    }

    private function flows(User $u)
    {
        return StudioFlow::where('user_id', $u->id)->orderBy('id')->get();
    }

    private function bells(User $u): int
    {
        return AdminNotification::where('type', 'warning')->latest('id')->take(30)->get()->filter(fn ($n) => (int) ($n->data['user_id'] ?? 0) === $u->id)->count();
    }

    public function test_bet_takes_coins_and_is_logged_with_its_studio(): void
    {
        $u = $this->player(1000);
        $r = $this->submit($u, $this->newSession(), 100, 1);

        $this->assertTrue($r->ok);
        $this->assertSame(900, $r->balance);
        $this->assertSame(900, $this->balance($u));
        $f = $this->flows($u)->first();
        $this->assertSame([2, 1, 'applied', 100, 900, '1.2.3.4'], [(int) $f->studio, (int) $f->type, $f->status, (int) $f->credited, (int) $f->balance_after, $f->ip]);
    }

    public function test_the_studio_number_is_kept_on_the_line(): void
    {
        $u = $this->player(1000);
        $this->submit($u, $this->newSession(), 100, 1, [], 5);

        $this->assertSame(5, (int) $this->flows($u)->first()->studio);
    }

    public function test_bet_above_balance_is_refused_and_balance_never_goes_negative(): void
    {
        $u = $this->player(50);
        $r = $this->submit($u, $this->newSession(), 51, 1);

        $this->assertFalse($r->ok);
        $this->assertSame('insufficient', $r->reason);
        $this->assertSame(50, $r->balance);
        $this->assertSame(50, $this->balance($u));
        $f = $this->flows($u)->first();
        $this->assertSame(['rejected', 'insufficient'], [$f->status, $f->reason]);
        $this->assertSame(1, $this->bells($u));
    }

    public function test_bet_of_exactly_the_balance_passes_and_leaves_zero(): void
    {
        $u = $this->player(50);
        $this->assertTrue($this->submit($u, $this->newSession(), 50, 1)->ok);
        $this->assertSame(0, $this->balance($u));
    }

    /** @dataProvider badBodies */
    public function test_bad_amount_or_type_is_refused_and_logged(mixed $amount, mixed $type, string $reason): void
    {
        $u = $this->player(1000);
        $r = $this->submit($u, $this->newSession(), $amount, $type);

        $this->assertFalse($r->ok);
        $this->assertSame($reason, $r->reason);
        $this->assertSame(1000, $this->balance($u));
        $f = $this->flows($u)->first();
        $this->assertSame(['rejected', $reason], [$f->status, $f->reason]);
    }

    public static function badBodies(): array
    {
        $a = 'invalid_amount';
        $t = 'invalid_type';

        return [
            'negative' => [-5, 1, $a], 'zero' => [0, 1, $a], 'null' => [null, 1, $a], 'text' => ['abc', 1, $a], 'fraction' => [12.5, 1, $a],
            'exponent' => ['1e3', 1, $a], 'array' => [[5], 1, $a], 'true' => [true, 1, $a], 'type 0' => [10, 0, $t], 'type 3' => [10, 3, $t],
            'type null' => [10, null, $t], 'type text' => [10, 'x', $t], 'type array' => [10, [1], $t],
        ];
    }

    public function test_amounts_as_digits_are_accepted(): void
    {
        $u = $this->player(1000);
        $this->assertTrue($this->submit($u, $this->newSession(), '100', '1')->ok);
        $this->assertSame(900, $this->balance($u));
    }

    public function test_win_after_bet_is_paid(): void
    {
        $u = $this->player(1000);
        $s = $this->newSession();
        $this->submit($u, $s, 100, 1);
        $r = $this->submit($u, $s, 250, 2);

        $this->assertSame(['ok', 1150], [$r->reason, $r->balance]);
        $this->assertSame(1150, $this->balance($u));
    }

    public function test_win_in_a_session_with_no_bet_is_refused_and_the_staff_is_told(): void
    {
        $u = $this->player(1000);
        $r = $this->submit($u, $this->newSession(), 250, 2);

        $this->assertFalse($r->ok);
        $this->assertSame('win_without_bet', $r->reason);
        $this->assertSame(1000, $this->balance($u));
        $this->assertSame('win_without_bet', $this->flows($u)->first()->reason);
        $this->assertSame(1, $this->bells($u));
    }

    public function test_win_after_a_bet_of_another_session_is_refused(): void
    {
        $u = $this->player(1000);
        $this->submit($u, $this->newSession(), 100, 1);

        $this->assertSame('win_without_bet', $this->submit($u, $this->newSession(), 250, 2)->reason);
        $this->assertSame(900, $this->balance($u));
    }

    public function test_win_after_the_bet_window_is_refused_and_inside_it_paid(): void
    {
        $u = $this->player(1000);
        $s = $this->newSession();
        $this->submit($u, $s, 100, 1);
        DB::table('f_games_utd__wave_flows')->where('user_id', $u->id)->update(['created_at' => now()->subMinutes(11)]);
        $this->assertSame('win_without_bet', $this->submit($u, $s, 250, 2)->reason);

        DB::table('f_games_utd__wave_flows')->where('user_id', $u->id)->update(['created_at' => now()->subMinutes(9)]);
        $this->assertSame('ok', $this->submit($u, $s, 250, 2)->reason);
        $this->assertSame(1150, $this->balance($u));
    }

    public function test_same_win_twice_inside_three_seconds_is_paid_once_and_answered_the_same(): void
    {
        $u = $this->player(1000);
        $s = $this->newSession();
        $this->submit($u, $s, 100, 1);
        $first = $this->submit($u, $s, 250, 2);
        $second = $this->submit($u, $s, 250, 2);

        $this->assertTrue($second->ok);
        $this->assertSame('duplicate', $second->reason);
        $this->assertSame($first->balance, $second->balance);
        $this->assertSame(1150, $this->balance($u));
        $this->assertSame(['applied', 'applied', 'duplicate'], $this->flows($u)->pluck('status')->all());
    }

    public function test_an_equal_win_with_no_new_bet_is_held_and_with_one_it_is_paid(): void
    {
        $u = $this->player(1000);
        $s = $this->newSession();
        $this->submit($u, $s, 100, 1);
        $this->submit($u, $s, 250, 2);
        $this->travel(10)->seconds();

        $r = $this->submit($u, $s, 250, 2);

        $this->assertTrue($r->ok, 'the provider is answered with success and does not send it again');
        $this->assertSame(['held', 1150], [$r->reason, $r->balance]);
        $f = $this->flows($u)->last();
        $this->assertSame(['held', 'no_bet_left', 0, 250], [$f->status, $f->reason, (int) $f->credited, (int) $f->held]);
        $this->assertSame(1, $this->bells($u));

        $this->travel(10)->seconds();
        $this->submit($u, $s, 100, 1);
        $this->assertSame('ok', $this->submit($u, $s, 250, 2)->reason, 'a new bet stands behind it');
        $this->assertSame(1300, $this->balance($u));
    }

    public function test_equal_wins_close_together_with_a_bet_for_each_are_held_not_lost_and_one_more_is_a_repeat(): void
    {
        $u = $this->player(1000);
        $s = $this->newSession();
        foreach ([1, 2, 3] as $_) {
            $this->submit($u, $s, 100, 1);
        }

        $reasons = array_map(fn () => $this->submit($u, $s, 250, 2)->reason, range(1, 4));

        $this->assertSame(['ok', 'held', 'held', 'duplicate'], $reasons, 'three bets: one paid, two for a person to decide, the fourth has no bet');
        $this->assertSame(950, $this->balance($u));
        $this->assertSame(500, (int) $this->flows($u)->where('reason', 'no_bet_left')->sum('held'));
    }

    public function test_an_old_bet_that_lost_does_not_pay_a_repeat(): void
    {
        $u = $this->player(1000);
        $s = $this->newSession();
        $this->submit($u, $s, 100, 1);
        $this->travel(20)->seconds();
        $this->submit($u, $s, 100, 1);
        $this->submit($u, $s, 250, 2);
        $this->travel(1)->seconds();
        $this->submit($u, $s, 250, 2);
        $this->travel(10)->seconds();
        $this->submit($u, $s, 250, 2);

        $this->assertSame(1050, $this->balance($u), 'paid once');
    }

    public function test_free_spins_of_one_bet_are_paid_while_their_amounts_differ_and_up_to_the_most_one_bet_may_have(): void
    {
        $u = $this->player(1000);
        $s = $this->newSession();
        $this->submit($u, $s, 100, 1);
        foreach ([30, 40, 50] as $win) {
            $this->assertSame('ok', $this->submit($u, $s, $win, 2)->reason);
            $this->travel(5)->seconds();
        }
        $this->assertSame(1020, $this->balance($u));

        $bet = $this->flows($u)->first();
        DB::table('f_games_utd__wave_flows')->insert(array_map(fn (int $i) => [
            'studio' => 2, 'user_id' => $u->id, 'session_id' => $s, 'type' => 2, 'amount' => 1000 + $i, 'credited' => 0, 'held' => 0, 'status' => 'applied', 'created_at' => $bet->created_at,
        ], range(1, StudioWallet::WINS_PER_BET - 3)));

        $this->travel(5)->minutes();
        $r = $this->submit($u, $s, 60, 2);
        $this->assertSame(['held', 'no_bet_left'], [$r->reason, $this->flows($u)->last()->reason]);
        $this->assertSame(1020, $this->balance($u));
    }

    public function test_a_win_held_for_its_bet_adds_nothing_to_the_studios_net(): void
    {
        $caps = ['studio_hold_hour' => 1000, 'studio_block_hour' => 1200];
        $a = $this->player(1000);
        $s = $this->newSession();
        $this->submit($a, $s, 100, 1, $caps, self::STUDIO);
        $this->submit($a, $s, 600, 2, $caps, self::STUDIO);
        $this->travel(10)->seconds();
        $held = $this->submit($a, $s, 600, 2, $caps, self::STUDIO);
        $this->assertSame(['held', null], [$held->reason, $held->block]);

        $this->assertSame('ok', $this->submit($a, $s, 500, 2, $caps, self::STUDIO)->reason, '600 + 500 - 100 = 1000: the held one is not counted');
    }

    public function test_a_win_of_another_amount_or_session_inside_the_window_is_not_a_repeat(): void
    {
        $u = $this->player(1000);
        $s = $this->newSession();
        $this->submit($u, $s, 100, 1);
        $this->submit($u, $s, 250, 2);
        $this->submit($u, $s, 300, 2);
        $s2 = $this->newSession();
        $this->submit($u, $s2, 10, 1);
        $this->submit($u, $s2, 250, 2);

        $this->assertSame(1690, $this->balance($u));
    }

    public function test_two_equal_bets_in_a_row_are_both_taken(): void
    {
        $u = $this->player(1000);
        $s = $this->newSession();
        $this->submit($u, $s, 100, 1);
        $this->submit($u, $s, 100, 1);

        $this->assertSame(800, $this->balance($u));
    }

    public function test_a_win_above_the_single_limit_is_held_in_full_not_refused(): void
    {
        $u = $this->player(1000);
        $s = $this->newSession();
        $caps = ['max_single_win' => 500];
        $this->submit($u, $s, 100, 1, $caps);
        $r = $this->submit($u, $s, 501, 2, $caps);

        $this->assertTrue($r->ok);
        $this->assertSame(['held', 900], [$r->reason, $r->balance]);
        $this->assertSame(900, $this->balance($u));
        $f = $this->flows($u)->last();
        $this->assertSame(['held', 'single_cap', 0, 501, 501], [$f->status, $f->reason, (int) $f->credited, (int) $f->held, (int) $f->amount]);
        $this->assertSame(1, $this->bells($u));
    }

    public function test_a_win_at_the_single_limit_is_paid(): void
    {
        $u = $this->player(1000);
        $s = $this->newSession();
        $this->submit($u, $s, 100, 1, ['max_single_win' => 500]);
        $this->assertSame('ok', $this->submit($u, $s, 500, 2, ['max_single_win' => 500])->reason);
        $this->assertSame(1400, $this->balance($u));
    }

    public function test_the_day_net_limit_holds_only_the_excess_and_a_loss_opens_no_room(): void
    {
        $u = $this->player(1000);
        $s = $this->newSession();
        $caps = ['max_net_win_per_day' => 300];
        $this->submit($u, $s, 100, 1, $caps);                  // net -100
        $r = $this->submit($u, $s, 450, 2, $caps);             // room = 300 - (-100) = 400: 400 paid, 50 held

        $this->assertSame('held', $r->reason);
        $this->assertSame(1300, $this->balance($u));
        $f = $this->flows($u)->last();
        $this->assertSame(['held', 'day_cap', 400, 50], [$f->status, $f->reason, (int) $f->credited, (int) $f->held]);

        $again = $this->submit($u, $s, 70, 2, $caps);          // no room left: all held
        $this->assertSame('held', $again->reason);
        $this->assertSame(1300, $this->balance($u));
    }

    public function test_the_day_net_is_per_player_and_per_studio_and_starts_again_each_day(): void
    {
        $caps = ['max_net_win_per_day' => 300];
        $a = $this->player(1000);
        $b = $this->player(1000);
        $sa = $this->newSession();
        $sb = $this->newSession();
        $this->submit($a, $sa, 10, 1, $caps);
        $this->submit($a, $sa, 310, 2, $caps);                 // net 300: at the limit
        $this->submit($b, $sb, 10, 1, $caps);
        $this->assertSame('ok', $this->submit($b, $sb, 300, 2, $caps)->reason);   // another player: own day

        $this->submit($a, $sa, 20, 1, $caps, 3);               // another studio keeps its own day
        $this->assertSame('ok', $this->submit($a, $sa, 25, 2, $caps, 3)->reason);

        DB::table('f_games_utd__wave_flows')->where('user_id', $a->id)->update(['created_at' => now()->subDay()->subMinutes(5)]);
        $this->submit($a, $sa, 20, 1, $caps);
        $this->assertSame('ok', $this->submit($a, $sa, 200, 2, $caps)->reason);   // yesterday does not count
    }

    public function test_calls_a_minute_are_capped_and_the_staff_is_told(): void
    {
        $u = $this->player(1000);
        $s = $this->newSession();
        $caps = ['rate_per_minute' => 3];
        foreach ([1, 2, 3] as $_) {
            $this->assertTrue($this->submit($u, $s, 1, 1, $caps)->ok);
        }
        $r = $this->submit($u, $s, 1, 1, $caps);

        $this->assertFalse($r->ok);
        $this->assertSame('rate_limited', $r->reason);
        $this->assertSame(997, $this->balance($u));
        $this->assertSame('rate_limited', $this->flows($u)->last()->reason);
        $this->assertSame(1, $this->bells($u));
    }

    public function test_calls_older_than_a_minute_do_not_count(): void
    {
        $u = $this->player(1000);
        $s = $this->newSession();
        $caps = ['rate_per_minute' => 2];
        $this->submit($u, $s, 1, 1, $caps);
        $this->submit($u, $s, 1, 1, $caps);
        DB::table('f_games_utd__wave_flows')->where('user_id', $u->id)->update(['created_at' => now()->subMinutes(2)]);

        $this->assertTrue($this->submit($u, $s, 1, 1, $caps)->ok);
    }

    public function test_one_bell_per_player_and_reason_in_ten_minutes(): void
    {
        $u = $this->player(10);
        $s = $this->newSession();
        foreach ([1, 2, 3] as $_) {
            $this->submit($u, $s, 99, 1);
        }

        $this->assertCount(3, $this->flows($u));
        $this->assertSame(1, $this->bells($u));
    }

    public function test_games_switch_closed_refuses_bets(): void
    {
        $u = $this->player(1000);
        $this->switchGames(false);

        $this->assertSame('insufficient', $this->submit($u, $this->newSession(), 10, 1)->reason);
        $this->assertSame(1000, $this->balance($u));
    }

    public function test_user_gone_is_user_missing(): void
    {
        $u = $this->player(10);
        DB::table('users')->where('id', $u->id)->delete();
        $s = $this->newSession();

        $this->assertSame('user_missing', $this->submit($u, $s, 1, 1)->reason);
        $this->assertSame('user_missing', $this->submit($u, $s, 1, 2)->reason);
    }

    public function test_a_long_text_in_the_amount_is_kept_cut_to_64_and_nothing_is_logged_as_an_error(): void
    {
        Log::spy();
        $u = $this->player(100);
        $this->submit($u, $this->newSession(), str_repeat('x', 500), 1);

        $this->assertSame(64, strlen((string) $this->flows($u)->first()->raw_amount));
        Log::shouldNotHaveReceived('error');
    }

    /** @return array{0:list<StudioOutcome>,1:list<User>} A wins 800 (paid), B wins 800 (half is over), C wins 50 (all over), each after a bet of 100 */
    private function threePlayersWin(array $caps): array
    {
        $out = [];
        $players = [];
        foreach ([800, 800, 50] as $win) {
            $u = $this->player(1000);
            $s = $this->newSession();
            $this->submit($u, $s, 100, 1, $caps, self::STUDIO);
            $out[] = $this->submit($u, $s, $win, 2, $caps, self::STUDIO);
            $players[] = $u;
        }

        return [$out, $players];
    }

    public function test_the_studio_hour_limit_holds_what_is_over_across_different_players(): void
    {
        $bell = (int) AdminNotification::max('id');
        [[$a, $b, $c], [, $pb, $pc]] = $this->threePlayersWin(['studio_hold_hour' => 1000]);

        $this->assertSame(['ok', 1700], [$a->reason, $a->balance]);
        $this->assertSame(['held', 1300], [$b->reason, $b->balance], 'room was 400: 400 paid, 400 held');
        $this->assertSame(['held', 900], [$c->reason, $c->balance], 'no room left: all held');
        $f = $this->flows($pb)->last();
        $this->assertSame(['held', 'studio_hour_cap', 400, 400], [$f->status, $f->reason, (int) $f->credited, (int) $f->held]);
        $this->assertSame('studio_hour_cap', $this->flows($pc)->last()->reason);
        $this->assertSame(1, AdminNotification::where('id', '>', $bell)->get()->filter(fn ($n) => ($n->data['reason'] ?? null) === 'studio_hour_cap')->count(), 'one bell for the whole studio, not one per player');
    }

    public function test_the_studio_day_limit_holds_what_is_over_across_different_players(): void
    {
        [[$a, $b, $c], [, $pb]] = $this->threePlayersWin(['studio_hold_day' => 1000]);

        $this->assertSame('ok', $a->reason);
        $this->assertSame(['held', 1300], [$b->reason, $b->balance]);
        $this->assertSame(['held', 900], [$c->reason, $c->balance]);
        $this->assertSame('studio_day_cap', $this->flows($pb)->last()->reason);
    }

    public function test_the_hour_forgets_what_is_older_than_an_hour_and_the_day_does_not(): void
    {
        $this->travelTo(now()->startOfDay()->addHours(10));
        $a = $this->player(1000);
        $sa = $this->newSession();
        $this->submit($a, $sa, 100, 1, ['studio_hold_hour' => 1000], self::STUDIO);
        $this->assertSame('ok', $this->submit($a, $sa, 1100, 2, ['studio_hold_hour' => 1000], self::STUDIO)->reason);

        $this->travelTo(now()->startOfDay()->addHours(11)->addMinutes(30));
        $b = $this->player(1000);
        $sb = $this->newSession();
        $this->submit($b, $sb, 100, 1, ['studio_hold_hour' => 1000], self::STUDIO);
        $this->assertSame('ok', $this->submit($b, $sb, 1100, 2, ['studio_hold_hour' => 1000], self::STUDIO)->reason, 'the first win is 90 minutes old: not in the hour');

        $c = $this->player(1000);
        $sc = $this->newSession();
        $this->submit($c, $sc, 100, 1, ['studio_hold_day' => 1000], self::STUDIO);
        $held = $this->submit($c, $sc, 500, 2, ['studio_hold_day' => 1000], self::STUDIO);
        $this->assertSame('held', $held->reason, 'the day still holds both earlier wins');
        $this->assertSame('studio_day_cap', $this->flows($c)->last()->reason);
    }

    public function test_a_win_that_takes_the_studio_past_its_stopping_limit_says_so_and_is_still_held_not_refused(): void
    {
        $caps = ['studio_hold_hour' => 500, 'studio_block_hour' => 1000];
        $a = $this->player(1000);
        $sa = $this->newSession();
        $this->submit($a, $sa, 100, 1, $caps, self::STUDIO);
        $first = $this->submit($a, $sa, 900, 2, $caps, self::STUDIO);
        $this->assertNull($first->block, 'asked 900, bet 100: net 800, under 1000');
        $this->assertSame(['held', 'studio_hour_cap', 600, 300], [$first->reason, $this->flows($a)->last()->reason, (int) $this->flows($a)->last()->credited, (int) $this->flows($a)->last()->held]);

        $b = $this->player(1000);
        $sb = $this->newSession();
        $this->submit($b, $sb, 100, 1, $caps, self::STUDIO);
        $second = $this->submit($b, $sb, 700, 2, $caps, self::STUDIO);

        $this->assertSame(StudioWallet::STUDIO_HOUR_BLOCK, $second->block);
        $this->assertTrue($second->ok, 'the provider is answered with success, the win is held');
        $this->assertSame(900, $second->balance);
        $this->assertSame([0, 700], [(int) $this->flows($b)->last()->credited, (int) $this->flows($b)->last()->held]);
    }

    public function test_the_day_has_its_own_stopping_limit(): void
    {
        $caps = ['studio_hold_day' => 500, 'studio_block_day' => 1000];
        $a = $this->player(1000);
        $sa = $this->newSession();
        $this->submit($a, $sa, 100, 1, $caps, self::STUDIO);

        $this->assertSame(StudioWallet::STUDIO_DAY_BLOCK, $this->submit($a, $sa, 1200, 2, $caps, self::STUDIO)->block);
    }

    public function test_a_repeat_a_refusal_and_a_bet_ask_nothing_of_the_studio(): void
    {
        $caps = ['studio_hold_hour' => 1000];
        $a = $this->player(1000);
        $s = $this->newSession();
        $this->submit($a, $s, 100, 1, $caps, self::STUDIO);
        $this->submit($a, $s, 400, 2, $caps, self::STUDIO);
        $this->assertSame('duplicate', $this->submit($a, $s, 400, 2, $caps, self::STUDIO)->reason);
        $this->submit($a, $s, 5000, 1, $caps, self::STUDIO);          // refused: more than the balance
        $this->assertSame('ok', $this->submit($a, $s, 600, 2, $caps, self::STUDIO)->reason, '400 + 600 - 100 = 900 of 1000: the repeat did not count');
    }

    /**
     * The studio's row is locked for the length of a win (MySQL only), so two players winning at once cannot both
     * read the same totals.
     */
    public function test_the_studios_row_is_locked_while_a_win_counts(): void
    {
        if (DB::connection()->getDriverName() !== 'mysql') {
            $this->markTestSkipped('row lock probe needs MySQL');
        }
        config(['database.connections.mysql_b' => config('database.connections.mysql')]);
        DB::table('f_games_utd__studios')->where('provider_code', 'qa-lock')->delete();
        DB::table('f_games_utd__studios')->insert(['provider_code' => 'qa-lock', 'number' => 4101, 'enabled' => 0, 'created_at' => now(), 'updated_at' => now()]);
        $u = $this->player(1000);
        $s = $this->newSession();
        $this->submit($u, $s, 100, 1, [], 4101);

        $fired = false;
        $probe = null;
        DB::listen(function ($q) use (&$fired, &$probe) {
            if ($fired || $q->connectionName !== 'mysql' || ! preg_match('/from `f_games_utd__studios`.*for update/is', $q->sql)) {
                return;
            }
            $fired = true;
            $b = DB::connection('mysql_b');
            $b->statement('SET SESSION innodb_lock_wait_timeout = 1');
            try {
                $b->table('f_games_utd__studios')->where('provider_code', 'qa-lock')->update(['updated_at' => now()]);
                $probe = 'second connection changed the studio row that the win holds';
            } catch (\Illuminate\Database\QueryException) {
                $probe = 'locked';
            }
        });

        try {
            $this->submit($u, $s, 50, 2, [], 4101);
        } finally {
            DB::table('f_games_utd__studios')->where('provider_code', 'qa-lock')->delete();
        }

        $this->assertTrue($fired, 'the win never selected the studio row FOR UPDATE: no lock at all');
        $this->assertSame('locked', $probe, (string) $probe);
    }

    public function test_a_huge_forged_win_above_the_single_limit_is_held_and_does_not_stop_the_studio(): void
    {
        $caps = ['studio_hold_hour' => 500, 'studio_block_hour' => 1000, 'studio_hold_day' => 500, 'studio_block_day' => 1000];
        $u = $this->player(1000);
        $s = $this->newSession();
        $this->submit($u, $s, 1, 1, $caps, self::STUDIO);

        $r = $this->submit($u, $s, 9_000_002, 2, $caps, self::STUDIO);

        $this->assertTrue($r->ok);
        $this->assertSame('held', $r->reason);
        $this->assertNull($r->block, 'one forged call of a huge amount must not close the studio for everybody');
        $f = $this->flows($u)->last();
        $this->assertSame(['held', 'single_cap', 0, 9_000_002], [$f->status, $f->reason, (int) $f->credited, (int) $f->held]);
        $this->assertSame(999, $this->balance($u));
    }

    public function test_after_such_a_win_an_honest_win_is_paid_and_does_not_stop_the_studio_by_the_day(): void
    {
        $caps = ['studio_hold_hour' => 500, 'studio_block_hour' => 1000, 'studio_hold_day' => 500, 'studio_block_day' => 1000];
        $a = $this->player(1000);
        $sa = $this->newSession();
        $this->submit($a, $sa, 1, 1, $caps, self::STUDIO);
        $this->submit($a, $sa, 30_000_002, 2, $caps, self::STUDIO);
        $b = $this->player(1000);
        $sb = $this->newSession();
        $this->submit($b, $sb, 100, 1, $caps, self::STUDIO);

        $r = $this->submit($b, $sb, 200, 2, $caps, self::STUDIO);

        $this->assertSame(['ok', 1100], [$r->reason, $r->balance], 'the huge held win is not in the day\'s net');
        $this->assertNull($r->block);
    }

    /** One account adds at most its own day limit to the studio's net, so it cannot reach the block alone. */
    public function test_one_player_adds_at_most_his_day_cap_to_the_studios_net(): void
    {
        $caps = ['max_net_win_per_day' => 100, 'studio_hold_hour' => 50, 'studio_block_hour' => 250];
        $out = [];
        foreach ([1, 2, 3] as $_) {
            $u = $this->player(1000);
            $s = $this->newSession();
            $this->submit($u, $s, 1, 1, $caps, self::STUDIO);
            $out[] = $this->submit($u, $s, 1200, 2, $caps, self::STUDIO);
        }

        $this->assertNull($out[0]->block, 'asked 1200 but counted 100: net 99');
        $this->assertNull($out[1]->block, 'net 198');
        $this->assertSame(StudioWallet::STUDIO_HOUR_BLOCK, $out[2]->block, 'the third account takes it to 297, past 250');
    }

    public function test_one_account_sending_many_wins_just_under_the_single_limit_never_reaches_the_block_alone(): void
    {
        $caps = ['max_net_win_per_day' => 3_000_000, 'studio_hold_hour' => 3_000_000, 'studio_block_hour' => 9_000_000, 'studio_hold_day' => 10_000_000, 'studio_block_day' => 30_000_000];
        $u = $this->player(10);
        $s = $this->newSession();
        $this->submit($u, $s, 1, 1, $caps, self::STUDIO);

        for ($i = 0; $i < 14; $i++) {
            $this->assertNull($this->submit($u, $s, 999_999 - $i, 2, $caps, self::STUDIO)->block, 'call ' . ($i + 1));
        }

        $this->assertLessThanOrEqual(10 + 3_000_000, $this->balance($u), 'and he was paid at most his own cap');
    }

    public function test_in_full_hold_every_win_is_held_and_one_above_the_single_limit_keeps_its_reason(): void
    {
        $caps = ['full_hold' => true];
        $u = $this->player(1000);
        $s = $this->newSession();
        $this->submit($u, $s, 100, 1, $caps, self::STUDIO);

        $small = $this->submit($u, $s, 5, 2, $caps, self::STUDIO);
        $huge = $this->submit($u, $s, 1_000_001, 2, $caps, self::STUDIO);

        $this->assertSame(['held', 900], [$small->reason, $small->balance]);
        $this->assertSame(['held', 900], [$huge->reason, $huge->balance]);
        $this->assertNull($small->block, 'the state is on already: nothing to announce again');
        $lines = $this->flows($u)->where('type', 2)->values();
        $this->assertSame(['studio_full_hold', 0, 5], [$lines[0]->reason, (int) $lines[0]->credited, (int) $lines[0]->held]);
        $this->assertSame(['single_cap', 0, 1_000_001], [$lines[1]->reason, (int) $lines[1]->credited, (int) $lines[1]->held]);
    }

    public function test_after_a_lift_only_what_is_asked_from_then_on_counts_for_the_block(): void
    {
        $caps = ['studio_hold_hour' => 500, 'studio_block_hour' => 1000];
        $a = $this->player(1000);
        $sa = $this->newSession();
        $this->submit($a, $sa, 100, 1, $caps, self::STUDIO);
        $this->assertSame(StudioWallet::STUDIO_HOUR_BLOCK, $this->submit($a, $sa, 1500, 2, $caps, self::STUDIO)->block);

        $this->travel(5)->seconds();
        $lifted = now()->getTimestamp();
        $b = $this->player(1000);
        $sb = $this->newSession();
        $this->submit($b, $sb, 100, 1, $caps + ['full_hold_lifted_at' => $lifted], self::STUDIO);

        $this->assertNull($this->submit($b, $sb, 200, 2, $caps + ['full_hold_lifted_at' => $lifted], self::STUDIO)->block, 'the 1500 asked before the lift are the past');
    }

    /**
     * The state of the full hold is asked AFTER the studio's row is locked, so a change that committed meanwhile is
     * seen.
     */
    public function test_the_full_hold_is_read_after_the_studios_row_is_locked(): void
    {
        $locked = false;
        DB::listen(function ($q) use (&$locked) {
            if (str_contains($q->sql, 'f_games_utd__studios')) {
                $locked = true;
            }
        });
        $u = $this->player(1000);
        $s = $this->newSession();
        $this->submit($u, $s, 100, 1, [], self::STUDIO);
        $asked = null;
        $state = function () use (&$locked, &$asked): array {
            $asked = $locked;

            return ['full_hold' => $locked, 'full_hold_lifted_at' => null];
        };
        $locked = false;

        $r = $this->submit($u, $s, 50, 2, ['full_hold_state' => $state], self::STUDIO);

        $this->assertTrue($asked, 'the state was asked before the studio row was read: it could be stale');
        $this->assertSame('held', $r->reason, 'and the state that was true at that moment is the one used');
    }
}
