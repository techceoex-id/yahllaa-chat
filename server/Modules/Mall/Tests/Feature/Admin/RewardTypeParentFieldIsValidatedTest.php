<?php

namespace Modules\Mall\Tests\Feature\Admin;

use App\Models\Admin;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Support\Facades\DB;
use Tests\Concerns\ProvisionsAdminRbac;
use Tests\TestCase;

/**
 * The select that picks a reward form's when() branch (type / target_type) needs required|in:<its when() values>. A
 * blank or unknown value opens no
 * branch, so no target field is demanded and the insert hits the NOT NULL `target` column: a 500 instead of a form
 * error.
 */
class RewardTypeParentFieldIsValidatedTest extends TestCase
{
    use DatabaseTransactions;
    use ProvisionsAdminRbac;

    protected function setUp(): void
    {
        parent::setUp();
        \Modules\Mall\Tests\Support\HostLevelSwitch::open();

        $this->withoutMiddleware(\App\Http\Middleware\VerifyCsrfToken::class);

        $adminId = DB::table('admin_users')->insertGetId([
            'email' => 'qa-reward-' . uniqid(), 'password' => bcrypt('x'), 'name' => 'qa', 'type' => 'employee',
            'created_at' => now(), 'updated_at' => now(),
        ]);
        $roleId = $this->adminRoleId('administrator');
        DB::table('admin_role_users')->insert(['role_id' => $roleId, 'user_id' => $adminId, 'created_at' => now(), 'updated_at' => now()]);
        $permissionId = DB::table('admin_permissions')->insertGetId([
            'name' => 'All permission ' . uniqid(), 'slug' => '*-' . uniqid(), 'http_method' => '', 'http_path' => '*',
            'created_at' => now(), 'updated_at' => now(),
        ]);
        DB::table('admin_role_permissions')->insert(['role_id' => $roleId, 'permission_id' => $permissionId, 'created_at' => now(), 'updated_at' => now()]);

        $this->actingAs(Admin::find($adminId), 'admin');
    }

    /**
     * @return array{0: string, 1: string, 2: string, 3: string, 4: array} uri, table, owner column, parent column, valid payload
     */
    private function screen(string $name): array
    {
        switch ($name) {
            case 'host_level':
                $owner = DB::table('host_levels')->insertGetId(['img' => 'x.png', 'level' => random_int(900000, 999999), 'created_at' => now(), 'updated_at' => now()]);

                return ["/admin/host-level-reward/{$owner}", 'host_level_rewards', 'host_level_id', 'type',
                    ['host_level_id' => $owner, 'type' => 'coins', 'target3' => '5']];
            case 'milestone':
                $owner = DB::table('milestones')->insertGetId(['name' => 'qa', 'slug' => 'qa-' . uniqid(), 'created_at' => now(), 'updated_at' => now()]);

                return ["/admin/milestone-rewards/{$owner}", 'milestone_rewards', 'milestone_id', 'type',
                    ['milestone_id' => $owner, 'type' => 'vip', 'rewardable_id2' => (string) DB::table('o_vips')->insertGetId(['name' => 'qa-vip-' . uniqid(), 'created_at' => now(), 'updated_at' => now()]), 'expire' => '10']];
            case 'charge_event':
                $owner = DB::table('charge_events')->insertGetId(['created_at' => now(), 'updated_at' => now()]);

                return ["/admin/target-events-gift/{$owner}", 'reward_charges', 'charge_event_id', 'type',
                    ['charge_event_id' => $owner, 'type' => 'coins', 'target_coins' => '5', 'expire' => '1']];
        }

        throw new \LogicException($name);
    }

    public static function screens(): array
    {
        return ['host level reward' => ['host_level'], 'milestone reward' => ['milestone'], 'charge event reward' => ['charge_event']];
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:HostLevel')]
    #[\PHPUnit\Framework\Attributes\Group('needs:Milestones')]
    #[\PHPUnit\Framework\Attributes\Group('needs:Vip')]
    #[\PHPUnit\Framework\Attributes\DataProvider('screens')]
    public function test_a_valid_create_still_saves(string $name): void
    {
        [$uri, $table, $ownerColumn, , $payload] = $this->screen($name);

        $response = $this->post($uri, $payload);

        $response->assertStatus(302);
        $response->assertSessionHasNoErrors();
        $this->assertSame(1, DB::table($table)->where($ownerColumn, $payload[$ownerColumn])->count());
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:HostLevel')]
    #[\PHPUnit\Framework\Attributes\Group('needs:Milestones')]
    #[\PHPUnit\Framework\Attributes\Group('needs:Vip')]
    #[\PHPUnit\Framework\Attributes\DataProvider('screens')]
    public function test_a_blank_or_unknown_branch_value_is_a_form_error_not_a_500(string $name): void
    {
        foreach (['blank' => '', 'unknown' => 'qa-none-of-them'] as $kind => $value) {
            [$uri, $table, $ownerColumn, $parent, $payload] = $this->screen($name);
            $payload[$parent] = $value;

            $response = $this->post($uri, $payload);

            $this->assertSame(302, $response->getStatusCode(), "{$kind} {$parent}: " . substr((string) $response->getContent(), 0, 300));
            $response->assertSessionHasErrors($parent);
            $this->assertSame(0, DB::table($table)->where($ownerColumn, $payload[$ownerColumn])->count(), "{$kind} {$parent} inserted a row");
            session()->forget('errors');
        }
    }
}
