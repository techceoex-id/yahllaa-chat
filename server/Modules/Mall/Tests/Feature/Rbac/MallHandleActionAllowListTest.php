<?php

namespace Modules\Mall\Tests\Feature\Rbac;

use App\Admin\Support\HandleActionRegistry;
use App\Models\Admin;
use App\Models\User;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Testing\TestResponse;
use Modules\Mall\Admin\Actions\WareDedicateAction;
use Tests\Concerns\ProvisionsAdminRbac;
use Tests\TestCase;

/**
 * The panel's shared executor (/admin/_handle_action_) runs the action class the request names. The store registers its own action with no
 * permission list (permissions null), which is only safe while the class enforces its own authorize(); this holds that line for the store.
 * Every request sends X-Requested-With: a laravel-admin denial otherwise exit()s and kills the PHPUnit process.
 */
class MallHandleActionAllowListTest extends TestCase
{
    use DatabaseTransactions;
    use ProvisionsAdminRbac;

    protected function setUp(): void
    {
        parent::setUp();
        Http::fake(['*' => Http::response(['name' => 'x'], 200)]);
    }

    private function actorHolding(string ...$slugs): Admin
    {
        $id = DB::table('admin_users')->insertGetId([
            'email' => 'mallal_' . uniqid(), 'password' => bcrypt('x'), 'name' => 'mall allow list',
            'type' => 'employee', 'created_at' => now(), 'updated_at' => now(),
        ]);

        foreach ($slugs as $slug) {
            $permissionId = DB::table('admin_permissions')->where('slug', $slug)->value('id');
            $this->assertNotNull($permissionId, "{$slug} has no admin_permissions row: no role editor can hand it out");
            DB::table('admin_user_permissions')->insert([
                'user_id' => $id, 'permission_id' => $permissionId, 'created_at' => now(), 'updated_at' => now(),
            ]);
        }

        Admin::flushAllCachedPermissions();

        return Admin::findOrFail($id);
    }

    private function press(Admin $actor, array $payload): TestResponse
    {
        $this->app['auth']->forgetGuards();

        return $this->actingAs($actor, 'admin')
            ->withHeaders(['X-Requested-With' => 'XMLHttpRequest'])
            ->post('/admin/_handle_action_', array_merge(['_action' => str_replace(chr(92), '_', WareDedicateAction::class)], $payload));
    }

    private function recipient(): User
    {
        $user = User::factory()->create(['is_logout' => 0, 'notification_id' => null]);
        $user->forceFill(['uid' => $user->id])->save();

        return $user->fresh();
    }

    private function ware(): int
    {
        return (int) DB::table('wares')->insertGetId([
            'name' => 'mallal ware ' . uniqid(), 'type' => 4, 'get_type' => 4, 'price' => 100, 'expire' => 30,
            'img2' => 'qa/x.png', 'value' => (string) random_int(1000000, 9999999),
            'created_at' => now(), 'updated_at' => now(),
        ]);
    }

    public function test_every_action_the_store_registers_without_a_permission_list_enforces_its_own_authorize(): void
    {
        $mine = [];
        foreach (HandleActionRegistry::actions() as $class => $rule) {
            if (str_starts_with($class, 'Modules' . chr(92) . 'Mall' . chr(92))) {
                $mine[$class] = $rule;
            }
        }

        $this->assertArrayHasKey(WareDedicateAction::class, $mine, 'the store registers its dedicate action');

        foreach ($mine as $class => $rule) {
            if ($rule['permissions'] === null) {
                $method = new \ReflectionMethod($class, 'authorize');
                $this->assertSame($class, $method->getDeclaringClass()->getName(), "{$class} has no permission in the list, so it must enforce its own authorize().");
            }
        }
    }

    public function test_the_dedicate_action_refuses_an_actor_without_the_store_gift_permission_and_writes_nothing(): void
    {
        // a writer (not view-only: the panel's guard refuses a view-only actor before the action is reached) that holds every gift slug but the one that grants
        $actor = $this->actorHolding('browse-gift-from-the-store', 'gift-switch-gift-from-the-store');
        $user = $this->recipient();
        $ware = $this->ware();

        $response = $this->press($actor, ['id' => $ware, 'days' => 5, 'user_uid' => (string) \App\Support\Identity\UserNumber::of($user)]);

        $this->assertNotSame('success', $response->json('toastr.type'), json_encode($response->json()));
        $this->assertSame(0, DB::table('packs')->where('user_id', $user->id)->where('target_id', $ware)->count(), 'nothing is granted');
    }

    public function test_the_dedicate_action_runs_for_an_actor_holding_the_store_gift_permission(): void
    {
        $actor = $this->actorHolding('browse-gift-from-the-store', 'create-gift-from-the-store');
        $user = $this->recipient();
        $ware = $this->ware();

        $response = $this->press($actor, ['id' => $ware, 'days' => 5, 'user_uid' => (string) \App\Support\Identity\UserNumber::of($user)]);

        $this->assertSame('success', $response->json('toastr.type'), json_encode($response->json('toastr')));
        $this->assertSame(1, DB::table('packs')->where('user_id', $user->id)->where('target_id', $ware)->count());
    }
}
