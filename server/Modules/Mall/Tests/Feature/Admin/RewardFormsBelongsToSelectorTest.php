<?php

namespace Modules\Mall\Tests\Feature\Admin;

use App\Models\Admin;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Support\Facades\DB;
use Tests\Concerns\ProvisionsAdminRbac;
use Tests\TestCase;

/**
 * A reward form picks a ware, a badge or a gift with Encore's modal selector. BelongsTo reads only the label from its
 * arguments, so a closure
 * passed as a fourth argument never runs: this pins that every create page carries the selector and that the dead
 * pattern does not come back.
 */
class RewardFormsBelongsToSelectorTest extends TestCase
{
    use ProvisionsAdminRbac, DatabaseTransactions;

    protected function setUp(): void
    {
        parent::setUp();
        \Modules\Mall\Tests\Support\HostLevelSwitch::open();
        \Modules\Mall\Tests\Support\FixturePackageRewardKinds::install(fn ($end) => $this->beforeApplicationDestroyed($end));

        if (DB::connection()->getDriverName() !== 'mysql') {
            $this->fail('The reward screens need the MySQL schema.');
        }

        DB::table('admin_users')->where('id', 1)->delete();
        $id = DB::table('admin_users')->insertGetId([
            'email' => 'qa-bt-admin-' . uniqid(), 'password' => bcrypt('x'), 'name' => 'QA belongsTo', 'type' => 'employee',
            ...(\Illuminate\Support\Facades\Schema::hasColumn('admin_users', 'country_id') ? ['country_id' => 0] : []), 'created_at' => now(), 'updated_at' => now(),
        ]);
        DB::table('admin_role_users')->insertOrIgnore(['role_id' => $this->adminRoleId('administrator'), 'user_id' => $id, 'created_at' => now(), 'updated_at' => now()]);
        $this->actingAs(Admin::find($id), 'admin');
    }

    /** One test per form, each carrying the group of the feature that owns the screen: a run without that feature leaves the form out, a run with it must render it. */
    private function assertTheFormCarriesTheModalSelector(string $uri): void
    {
        $response = $this->get($uri);

        $response->assertOk();
        $html = $response->getContent();
        $this->assertStringContainsString('belongsto', $html, "{$uri}: the modal selector (the real picker) is missing");
        $this->assertStringNotContainsString('data-load-url', $html, $uri);
        $this->assertStringNotContainsString('data-image-select', $html, $uri);
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:AdminPositions')]
    public function test_the_super_package_rewards_form_renders_and_carries_the_modal_selector(): void
    {
        $this->assertTheFormCarriesTheModalSelector('/admin/super-package-rewards/create');
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:RankingReward')]
    public function test_the_ranking_types_form_renders_and_carries_the_modal_selector(): void
    {
        $this->assertTheFormCarriesTheModalSelector('/admin/ranking-types/create');
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:HostLevel')]
    public function test_the_host_level_rewards_form_renders_and_carries_the_modal_selector(): void
    {
        $this->assertTheFormCarriesTheModalSelector('/admin/host-level-reward/1/create');
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:CP')]
    public function test_the_cp_level_gifts_form_renders_and_carries_the_modal_selector(): void
    {
        $this->assertTheFormCarriesTheModalSelector('/admin/cp-level-gifts/1/create');
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:Milestones')]
    public function test_the_milestone_rewards_form_renders_and_carries_the_modal_selector(): void
    {
        $this->assertTheFormCarriesTheModalSelector('/admin/milestone-rewards/1/create?reloaded=1');
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:EventPk')]
    public function test_the_pk_event_gifts_form_renders_and_carries_the_modal_selector(): void
    {
        $this->assertTheFormCarriesTheModalSelector('/admin/pk-events-gift/1/1/1/create');
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:EventChargeKing')]
    public function test_the_target_event_gifts_form_renders_and_carries_the_modal_selector(): void
    {
        $this->assertTheFormCarriesTheModalSelector('/admin/target-events-gift/1/create');
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:EventWeeklyCp')]
    public function test_the_weekly_cp_gifts_form_renders_and_carries_the_modal_selector(): void
    {
        $this->assertTheFormCarriesTheModalSelector('/admin/weekly-cp-gift/1/1/create');
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:EventWeeklyStar')]
    public function test_the_weekly_event_gifts_form_renders_and_carries_the_modal_selector(): void
    {
        $this->assertTheFormCarriesTheModalSelector('/admin/weekly-events-gift/1/1/create');
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:RoleRewards')]
    public function test_the_role_rewards_form_renders_and_carries_the_modal_selector(): void
    {
        $this->assertTheFormCarriesTheModalSelector('/admin/role-rewards/1/create');
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:RoomBoom')]
    public function test_the_room_boom_rewards_form_renders_and_carries_the_modal_selector(): void
    {
        $this->assertTheFormCarriesTheModalSelector('/admin/room_boom_rewards/1/create');
    }

    /** @return array<string, list<string>> file => the belongsTo calls that carry a closure as 4th argument */
    private function belongsToCallsWithAClosure(): array
    {
        $root = dirname(__DIR__, 5);
        $found = [];
        $files = (function () use ($root) {
            foreach (['app', 'Modules'] as $dir) {
                foreach (new \RecursiveIteratorIterator(new \RecursiveDirectoryIterator("{$root}/{$dir}", \FilesystemIterator::SKIP_DOTS)) as $file) {
                    if (! str_contains(str_replace('\\', '/', $file->getPathname()), '/node_modules/')) {
                        yield $file;
                    }
                }
            }
        })();

        foreach ($files as $file) {
            $path = str_replace('\\', '/', substr($file->getPathname(), strlen($root) + 1));
            if (! preg_match('#^(app|Modules)/.+\.php$#', $path) || preg_match('#^Modules/[^/]+/(Database|Tests)/#', $path)) {
                continue;
            }
            $src = (string) file_get_contents($file->getPathname());
            $offset = 0;
            while (preg_match('/->belongsTo\(/', $src, $m, PREG_OFFSET_CAPTURE, $offset)) {
                $i = $m[0][1] + strlen($m[0][0]);
                $offset = $i;
                $depth = 1;
                $quote = null;
                $commas = [];
                for ($n = strlen($src); $i < $n; $i++) {
                    $c = $src[$i];
                    if ($quote) {
                        if ($c === '\\') {
                            $i++;
                        } elseif ($c === $quote) {
                            $quote = null;
                        }
                    } elseif ($c === "'" || $c === '"') {
                        $quote = $c;
                    } elseif (strpos('([{', $c) !== false) {
                        $depth++;
                    } elseif (strpos(')]}', $c) !== false) {
                        if (--$depth === 0) {
                            break;
                        }
                    } elseif ($c === ',' && $depth === 1) {
                        $commas[] = $i;
                    }
                }
                if (count($commas) >= 3 && preg_match('/^\s*(static\s+)?(function|fn)\b/', substr($src, $commas[2] + 1, $i - $commas[2] - 1))) {
                    $found[$path][] = 'line ' . (substr_count(substr($src, 0, $m[0][1]), "\n") + 1);
                }
            }
        }

        return $found;
    }

    public function test_no_belongs_to_field_carries_a_closure_as_its_fourth_argument(): void
    {
        $this->assertSame([], $this->belongsToCallsWithAClosure(), 'Encore\'s BelongsTo never runs a 4th-argument closure: whatever is in it is dead. Configure the field by chaining on the returned field instead.');
    }
}
