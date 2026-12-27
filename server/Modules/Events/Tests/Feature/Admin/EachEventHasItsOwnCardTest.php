<?php

namespace Modules\Events\Tests\Feature\Admin;

use App\Models\Admin;
use App\Models\AppFeature;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Support\Facades\DB;
use Tests\Concerns\ProvisionsAdminRbac;
use Tests\TestCase;

/** The "App features" page of the panel: each event is turned off alone. One card used to turn off the weekly star, the PK event and the charge king together. */
class EachEventHasItsOwnCardTest extends TestCase
{
    use DatabaseTransactions, ProvisionsAdminRbac;

    private const EVENTS = ['weekly_star', 'pk_event', 'charge_king'];

    private function admin(): Admin
    {
        $tag = 'event-cards-' . uniqid();
        $id = DB::table('admin_users')->insertGetId(['email' => $tag, 'password' => bcrypt('x'), 'name' => $tag, 'type' => 'employee', 'created_at' => now(), 'updated_at' => now()]);
        $role = $this->adminRoleId($tag, ['name' => $tag]);
        DB::table('admin_role_users')->insert(['role_id' => $role, 'user_id' => $id, 'created_at' => now(), 'updated_at' => now()]);
        $all = DB::table('admin_permissions')->where('slug', '*')->value('id')
            ?: DB::table('admin_permissions')->insertGetId(['name' => '*', 'slug' => '*', 'http_method' => '', 'http_path' => '', 'created_at' => now(), 'updated_at' => now()]);
        DB::table('admin_role_permissions')->insert(['role_id' => $role, 'permission_id' => $all, 'created_at' => now(), 'updated_at' => now()]);

        return Admin::find($id);
    }

    public function test_each_event_is_a_card_of_its_own_on_the_page(): void
    {
        foreach (self::EVENTS as $slug) {
            AppFeature::updateOrCreate(['slug' => $slug], ['name' => 'Card of ' . $slug, 'name_ar' => 'Card of ' . $slug, 'status' => 1]);
        }

        $html = $this->actingAs($this->admin(), 'admin')->get('/admin/app-features')->assertOk()->getContent();

        $this->assertStringNotContainsString(implode(' + ', self::EVENTS), $html, 'no card turns the three off together');
        foreach (self::EVENTS as $slug) {
            $this->assertStringContainsString('Card of ' . $slug, $html);
        }
    }

    public function test_turning_one_event_off_leaves_the_others_on(): void
    {
        foreach (self::EVENTS as $slug) {
            AppFeature::updateOrCreate(['slug' => $slug], ['name' => $slug, 'status' => 1]);
        }

        $this->actingAs($this->admin(), 'admin')
            ->post('/admin/app-features/toggle-status', ['id' => AppFeature::where('slug', 'pk_event')->value('id'), 'status' => 0])->assertOk();

        $this->assertSame(['charge_king' => 1, 'pk_event' => 0, 'weekly_star' => 1], AppFeature::whereIn('slug', self::EVENTS)->orderBy('slug')->pluck('status', 'slug')->map(fn ($s) => (int) $s)->all());
    }

    public function test_the_cards_take_the_names_of_the_market_and_keep_what_is_off_off(): void
    {
        foreach ([['events', 'events', null, 1], ['pk_event', 'Pk Event Feature', 'ميزة أحداث الـ PK', 0], ['weekly_star', 'Weekly Star Feature', 'ميزة نجم الأسبوع', 0], ['charge_king', 'My recharge race', 'سباق الشحن', 0], ['game_welfare', 'game_welfare', null, 1]] as [$slug, $name, $ar, $status]) {
            AppFeature::updateOrCreate(['slug' => $slug], ['name' => $name, 'name_ar' => $ar, 'status' => $status]);
        }

        (require base_path('Modules/Events/Database/Migrations/2026_12_14_110000_name_the_event_cards_as_the_market_names_them.php'))->up();

        $rows = AppFeature::whereIn('slug', ['events', 'pk_event', 'weekly_star', 'charge_king', 'game_welfare'])->get()->keyBy('slug')->map(fn ($r) => [$r->name, $r->name_ar, (int) $r->status]);
        $this->assertSame(['Events', 'الفعاليات', 1], $rows['events']);
        $this->assertSame(['Official PK Event', 'PK الرسمي', 0], $rows['pk_event'], 'an event that was off stays off under its own card');
        $this->assertSame(['Weekly Star', 'نجم الأسبوع', 0], $rows['weekly_star']);
        $this->assertSame(['My recharge race', 'سباق الشحن', 0], $rows['charge_king'], 'a name somebody chose stays');
        $this->assertSame(['Game Welfare', 'رفاهية الألعاب', 1], $rows['game_welfare']);
    }
}
