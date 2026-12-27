<?php

namespace Modules\Events\Tests\Feature\Admin;

use App\Models\Admin;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use PHPUnit\Framework\Attributes\Group;
use Tests\Concerns\ProvisionsAdminRbac;
use Tests\Support\FillsRows;
use Tests\TestCase;

/**
 * A winner row whose reward row is gone (reward_id points at nothing) used to answer 500 on the weekly-star report,
 * because the image column read `$this->reward->type` on null. The report shows the row with the default coin image.
 */
class EventReportsWinnerWithoutRewardTest extends TestCase
{
    use ProvisionsAdminRbac, DatabaseTransactions, FillsRows;

    #[Group('needs:EventWeeklyStar')]
    public function test_weekly_star_report_renders_a_winner_whose_reward_row_is_missing(): void
    {
        if (DB::connection()->getDriverName() !== 'mysql') {
            $this->markTestSkipped('The admin screens need the MySQL schema.');
        }

        Cache::put('host_agency', 1);
        $admin = (int) DB::table('admin_users')->insertGetId([
            'email' => 'qa-evr-' . uniqid(), 'password' => bcrypt('x'), 'name' => 'QA EVR', 'type' => 'employee',
            ...(Schema::hasColumn('admin_users', 'country_id') ? ['country_id' => 0] : []),
            'created_at' => now(), 'updated_at' => now(),
        ]);
        DB::table('admin_role_users')->insertOrIgnore(['role_id' => $this->adminRoleId('administrator'), 'user_id' => $admin, 'created_at' => now(), 'updated_at' => now()]);
        $this->actingAs(Admin::find($admin), 'admin');

        $winner = $this->fillRow('users', ['name' => 'QAEVR-winner']);
        $missingReward = (int) DB::table('rewards')->max('id') + 1000;
        DB::table('winner_rewards')->insert(['winner_id' => $winner, 'reward_id' => $missingReward, 'type' => 'weekly_star', 'created_at' => now(), 'updated_at' => now()]);

        $this->get('/admin/event-reports?name=weekly_star')->assertOk()->assertSee('coin.png', false);
    }

    #[Group('needs:EventWeeklyStar')]
    #[Group('needs:Vip')]
    public function test_weekly_star_report_opens_with_winners_of_a_vip_prize_and_a_ware_prize(): void
    {
        if (DB::connection()->getDriverName() !== 'mysql') {
            $this->markTestSkipped('The admin screens need the MySQL schema.');
        }

        Cache::put('host_agency', 1);
        $admin = (int) DB::table('admin_users')->insertGetId([
            'email' => 'qa-evr-' . uniqid(), 'password' => bcrypt('x'), 'name' => 'QA EVR', 'type' => 'employee',
            ...(Schema::hasColumn('admin_users', 'country_id') ? ['country_id' => 0] : []),
            'created_at' => now(), 'updated_at' => now(),
        ]);
        DB::table('admin_role_users')->insertOrIgnore(['role_id' => $this->adminRoleId('administrator'), 'user_id' => $admin, 'created_at' => now(), 'updated_at' => now()]);
        $this->actingAs(Admin::find($admin), 'admin');

        $star = \Modules\Events\Entities\WeeklyStar::create(['type' => 'weekly_star', 'start_date' => now()->toDateString()]);
        $tierName = 'Prize-Tier-' . uniqid();
        $tier = $this->fillRow('o_vips', ['name' => $tierName, 'level' => 6000 + random_int(1, 900)]);
        foreach (['vip', 'ware'] as $i => $type) {
            $winner = $this->fillRow('users', ['name' => 'QAEVR-' . $type]);
            $reward = (int) DB::table('rewards')->insertGetId(['weekly_star_id' => $star->id, 'type' => $type, 'level' => $i + 1, 'target' => $type === 'vip' ? $tier : 1, 'expire' => 7, 'created_at' => now(), 'updated_at' => now()]);
            $winnerRow = (int) DB::table('winners')->insertGetId(['weekly_star_id' => $star->id, 'user_id' => $winner, 'level' => $i + 1, 'created_at' => now(), 'updated_at' => now()]);
            DB::table('winner_rewards')->insert(['winner_id' => $winnerRow, 'reward_id' => $reward, 'type' => 'weekly_star', 'created_at' => now(), 'updated_at' => now()]);
        }

        // the panel answers 200 with its error box when the grid throws, so the box and the winners are what is asserted
        $html = $this->get('/admin/event-reports?name=weekly_star')->assertOk()->getContent();
        $this->assertFalse(str_contains($html, __('An error occurred while loading this page.')), 'the weekly star tab drew the panel error box (the grid threw)');
        $this->assertFalse(str_contains($html, 'laravel-admin-exception-trace'), 'the weekly star tab drew the panel exception box (the grid threw)');
        $this->assertTrue(str_contains($html, 'QAEVR-vip'), 'the VIP winner is not in the weekly star tab');
        $this->assertTrue(str_contains($html, 'QAEVR-ware'), 'the ware winner is not in the weekly star tab');
        $this->assertTrue(str_contains($html, $tierName), 'the VIP prize is not named by its tier in the weekly star tab');
    }
}
