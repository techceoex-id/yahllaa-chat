<?php

namespace Modules\Mall\Tests\Feature\Rbac;

use App\Models\Admin;
use App\Models\User;
use Encore\Admin\Actions\Action;
use Encore\Admin\Actions\RowAction;
use Encore\Admin\Facades\Admin as AdminFacade;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Queue;
use Modules\Mall\Admin\Actions\WareDedicateAction;
use Modules\Mall\Models\Ware;
use Tests\Concerns\ProvisionsAdminRbac;
use Tests\TestCase;

/**
 * Giving a user an item (or a VIP level) from the panel needs `create-gift-from-the-store`. Every panel action of the
 * store asks for it itself
 * (authorize()), so the answer does not depend on which executor runs it: an action with no authorize() is open to
 * any signed-in admin.
 * The actions are read from the store's Admin/Actions folder, so a new action without the check fails here too.
 */
class DedicateActionNeedsTheGiftPermissionTest extends TestCase
{
    use DatabaseTransactions;
    use ProvisionsAdminRbac;

    protected function setUp(): void
    {
        parent::setUp();
        Queue::fake();
    }

    private function signIn(string ...$slugs): Admin
    {
        $id = DB::table('admin_users')->insertGetId([
            'email' => 'qa-dedicate-' . uniqid(), 'password' => bcrypt('x'), 'name' => 'QA dedicate', 'type' => 'employee', 'created_at' => now(), 'updated_at' => now(),
        ] + (\Illuminate\Support\Facades\Schema::hasColumn('admin_users', 'country_id') ? ['country_id' => 0] : []));

        foreach ($slugs as $slug) {
            $permissionId = DB::table('admin_permissions')->where('slug', $slug)->value('id');
            $this->assertNotNull($permissionId, "{$slug} has no admin_permissions row");
            DB::table('admin_user_permissions')->insert(['user_id' => $id, 'permission_id' => $permissionId, 'created_at' => now(), 'updated_at' => now()]);
        }

        Admin::flushAllCachedPermissions();
        $admin = Admin::findOrFail($id);
        $this->app['auth']->forgetGuards();
        session()->flush();
        Auth::shouldUse('admin');
        AdminFacade::guard()->login($admin);

        return $admin;
    }

    /** @return list<class-string<Action>> every panel action the store ships */
    private function storeActions(): array
    {
        $classes = [];
        foreach (glob(base_path('Modules/Mall/Admin/Actions/*.php')) as $file) {
            $class = 'Modules\\Mall\\Admin\\Actions\\' . basename($file, '.php');
            if (is_subclass_of($class, Action::class)) {
                $classes[] = $class;
            }
        }

        return $classes;
    }

    private function ware(): Ware
    {
        return Ware::findOrFail(DB::table('wares')->insertGetId([
            'name' => 'QA-DEDICATE-' . uniqid(), 'enable' => 1, 'level' => 0, 'exp' => 0, 'type' => 4, 'get_type' => 4, 'price' => 100, 'expire' => 30, 'num' => 1,
            'created_at' => now(), 'updated_at' => now(),
        ]));
    }

    public function test_an_admin_without_the_gift_permission_runs_no_store_action_and_no_pack_is_written(): void
    {
        $this->signIn('browse-gift-from-the-store');
        $user = User::factory()->create(['is_logout' => 0, 'notification_id' => null]);
        $ware = $this->ware();

        $letThrough = [];
        foreach ($this->storeActions() as $class) {
            $action = new $class();
            $row = $action instanceof RowAction ? $ware : null;
            // what the vendor executor does: passesAuthorization() on the row, then handle()
            if (! $action->passesAuthorization($row)) {
                continue;
            }
            $letThrough[] = class_basename($class);
            $request = Request::create('/admin/_handle_action_', 'POST', [
                'id' => $ware->id, 'days' => 5, 'user_id' => $user->id, 'user_uid' => (string) \App\Support\Identity\UserNumber::of($user),
            ]);
            $this->app->instance('request', $request);
            $action instanceof RowAction ? $action->handle($ware, $request) : $action->handle($request);
        }

        $this->assertSame(0, DB::table('packs')->where('user_id', $user->id)->count(), 'an admin without create-gift-from-the-store put an item in a bag through ' . implode(', ', $letThrough));
        $this->assertSame([], $letThrough, 'these store actions let an admin without create-gift-from-the-store through');
    }

    public function test_the_gift_permission_still_lets_the_store_tool_through(): void
    {
        $this->signIn('browse-gift-from-the-store', 'create-gift-from-the-store');

        $this->assertContains(WareDedicateAction::class, $this->storeActions(), 'the folder scan found the store tool');
        $this->assertTrue((new WareDedicateAction())->passesAuthorization());
    }
}
