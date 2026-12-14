<?php

namespace Modules\Mall\Tests\Feature\Rbac;

use App\Contracts\AdminRecordScope;
use App\Models\Admin;
use App\Models\User;
use Encore\Admin\Facades\Admin as AdminFacade;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Queue;
use Illuminate\Support\Facades\Schema;
use Modules\Mall\Admin\Actions\DedicateAction;
use Modules\Mall\Models\Ware;
use Tests\Concerns\ProvisionsAdminRbac;
use Tests\TestCase;

/**
 * The deprecated row tool DedicateAction keeps to the admin's area like WareDedicateAction: an admin who holds
 * `create-gift-from-the-store` and whose
 * area is country X gives nothing to a user of country Y, and no pack is written. The admin's area comes from the
 * AdminRecordScope contract
 * (Common::filteredAreaIds), which this test narrows to X; everything else of the contract is the installed one. A
 * user's country is the Profile
 * feature's column (users.country_id): without it a user has no country, and an admin with an area gives him nothing
 * either.
 */
class DedicateActionKeepsToTheAdminsAreaTest extends TestCase
{
    use DatabaseTransactions;
    use ProvisionsAdminRbac;

    private const AREA = 910001;

    private const OTHER_AREA = 910002;

    protected function setUp(): void
    {
        parent::setUp();
        Queue::fake();

        $inner = app(AdminRecordScope::class);
        $this->app->instance(AdminRecordScope::class, new class ($inner, [self::AREA]) implements AdminRecordScope {
            public function __construct(private AdminRecordScope $inner, private array $area)
            {
            }

            public function filteredScopedIds(): array
            {
                return $this->area;
            }

            public function constrainUsers($query, ?string $through = null)
            {
                return $this->inner->constrainUsers($query, $through);
            }

            public function constrainRows($query, array $scope)
            {
                return $this->inner->constrainRows($query, $scope);
            }

            public function ownAreaIds(object $admin): array
            {
                return $this->inner->ownAreaIds($admin);
            }

            public function areaBoundKinds(): array
            {
                return $this->inner->areaBoundKinds();
            }

            public function areaManagerKinds(): array
            {
                return $this->inner->areaManagerKinds();
            }

            public function territoryColumn(): ?string
            {
                return $this->inner->territoryColumn();
            }

            public function territoryExists(int $id): bool
            {
                return $this->inner->territoryExists($id);
            }

            public function scopedIds(): array
            {
                return $this->inner->scopedIds();
            }

            public function scopedIdsFor($adminId): array
            {
                return $this->inner->scopedIdsFor($adminId);
            }

            public function isIdInScope($areaId): bool
            {
                return in_array((int) $areaId, $this->area, true);
            }

            public function canPreviewScope(): bool
            {
                return $this->inner->canPreviewScope();
            }

            public function isUnrestrictedAccountType(?string $type): bool
            {
                return $this->inner->isUnrestrictedAccountType($type);
            }

            public function resolveScopeAccountId(): ?int
            {
                return $this->inner->resolveScopeAccountId();
            }

            public function accountScope(?int $adminId = null): array
            {
                return $this->inner->accountScope($adminId);
            }

            public function lookupAccount(int $adminId): array
            {
                return $this->inner->lookupAccount($adminId);
            }
        });

        $this->signInWithTheGiftPermission();
    }

    private function signInWithTheGiftPermission(): void
    {
        $id = DB::table('admin_users')->insertGetId([
            'email' => 'qa-dedicate-area-' . uniqid(), 'password' => bcrypt('x'), 'name' => 'QA dedicate area', 'type' => 'employee', 'created_at' => now(), 'updated_at' => now(),
        ] + (Schema::hasColumn('admin_users', 'country_id') ? ['country_id' => self::AREA] : []));
        foreach (['browse-gift-from-the-store', 'create-gift-from-the-store'] as $slug) {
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
    }

    private function userOf(?int $area): User
    {
        $user = User::factory()->create(['is_logout' => 0, 'notification_id' => null]);
        if ($area !== null) {
            Schema::disableForeignKeyConstraints();
            DB::table('users')->where('id', $user->id)->update(['country_id' => $area]);
            Schema::enableForeignKeyConstraints();
        }

        return $user->fresh();
    }

    private function ware(): Ware
    {
        return Ware::findOrFail(DB::table('wares')->insertGetId([
            'name' => 'QA-DEDICATE-AREA-' . uniqid(), 'enable' => 1, 'level' => 0, 'exp' => 0, 'type' => 4, 'get_type' => 4, 'price' => 100, 'expire' => 30, 'num' => 1,
            'created_at' => now(), 'updated_at' => now(),
        ]));
    }

    private function give(User $user, Ware $ware): void
    {
        $request = Request::create('/admin/_handle_action_', 'POST', ['id' => $ware->id, 'days' => 5, 'user_id' => $user->id]);
        $this->app->instance('request', $request);
        $action = new DedicateAction();
        $this->assertTrue($action->passesAuthorization($ware), 'the admin holds create-gift-from-the-store');
        $action->handle($ware, $request);
    }

    public function test_an_admin_with_an_area_gives_nothing_to_a_user_with_no_country(): void
    {
        $user = $this->userOf(null);

        $this->give($user, $this->ware());

        $this->assertSame(0, DB::table('packs')->where('user_id', $user->id)->count(), 'DedicateAction gave an item to a user outside the admin\'s area');
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:Profile')]
    public function test_an_admin_of_one_country_gives_nothing_to_a_user_of_another(): void
    {
        $user = $this->userOf(self::OTHER_AREA);

        $this->give($user, $this->ware());

        $this->assertSame(0, DB::table('packs')->where('user_id', $user->id)->count(), 'DedicateAction gave an item to a user outside the admin\'s area');
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:Profile')]
    public function test_the_same_admin_gives_to_a_user_of_his_own_country(): void
    {
        $user = $this->userOf(self::AREA);
        $ware = $this->ware();

        $this->give($user, $ware);

        $this->assertSame(1, DB::table('packs')->where('user_id', $user->id)->where('target_id', $ware->id)->count(), 'the gift inside the area is given');
    }
}
