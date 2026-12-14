<?php

namespace Modules\Mall\Tests\Feature\Vip;

use App\Http\Resources\Api\V1\MiniUserResource;
use App\Models\User;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

/**
 * The store owns privilege kind 18 (the coloured name) in the VIP's slot with the payload key `colored_name`; the VIP reads that key for the
 * `has_color_name` flag of the mini card. Without the store's registration (its `payload`) a VIP holder's card says false.
 */
class VipColoredNameReachesTheMiniCardTest extends TestCase
{
    use DatabaseTransactions;

    private function vipHolder(): User
    {
        $level = random_int(100, 900);
        $vipId = (int) DB::table('o_vips')->insertGetId([
            'level' => $level, 'name' => 'L' . $level, 'img' => 'q.png', 'price' => 1, 'expire' => 30,
            'created_at' => now(), 'updated_at' => now(),
        ]);
        $privilege = DB::table('vip_privileges')->where('type', 18)->value('id') ?: DB::table('vip_privileges')->insertGetId([
            'name' => 'P18', 'title' => 't', 'img1' => 'a.png', 'img2' => 'b.png',
            'type' => 18, 'color' => '#ff0000', 'created_at' => now(), 'updated_at' => now(),
        ]);
        DB::table('vip_prev')->insert(['o_vip_id' => $vipId, 'o_vip_privilege_id' => $privilege]);
        $user = User::factory()->create();
        DB::table('users_vips')->insert([
            'user_id' => $user->id, 'vip_id' => $vipId, 'level' => $level, 'is_used' => 1, 'expire' => time() + 86400 * 30,
            'created_at' => now(), 'updated_at' => now(),
        ]);

        return User::findOrFail($user->id);
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:Vip')]
    public function test_a_vip_holder_with_kind_18_has_the_flag_on_the_mini_card(): void
    {
        $card = (new MiniUserResource($this->vipHolder()))->resolve(request());

        $this->assertArrayHasKey('has_color_name', $card);
        $this->assertTrue($card['has_color_name']);
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:Vip')]
    public function test_a_user_without_a_level_has_it_off(): void
    {
        $card = (new MiniUserResource(User::findOrFail(User::factory()->create()->id)))->resolve(request());

        $this->assertArrayHasKey('has_color_name', $card);
        $this->assertFalse($card['has_color_name']);
    }
}
