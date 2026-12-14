<?php

namespace Modules\Mall\Tests\Feature\Wear;

use App\Http\Resources\Api\V1\MiniUserResource;
use App\Models\User;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

/**
 * The base's mini user card holds id, uid, name and what the features add to the 'mini_user' answer. The frame is the store's: it adds the worn
 * look's frame image and the ware id (Support/UserResourceParts). Another registration under the same owner for the same screen REPLACES this one
 * (UserPayload::extend keeps one closure per owner and screen), so the card would lose `frame_id` or take another image: pinned here.
 */
class MiniUserCardCarriesTheWornFrameTest extends TestCase
{
    use DatabaseTransactions;

    protected function setUp(): void
    {
        parent::setUp();
        if (DB::connection()->getDriverName() !== 'mysql') {
            $this->fail('needs the MySQL schema');
        }
    }

    private function card(User $user): array
    {
        return (new MiniUserResource($user))->resolve(request());
    }

    public function test_a_user_wearing_a_frame_has_its_image_and_id_in_the_card(): void
    {
        $ware = DB::table('wares')->insertGetId(['name' => 'MF-w', 'enable' => 1, 'level' => 0, 'exp' => 0, 'type' => 4, 'get_type' => 4, 'price' => 1, 'expire' => 30, 'num' => 1, 'img1' => 'mf1.png', 'img2' => 'mf2.png', 'show_img' => 'mf-show.png', 'image_type' => 'png', 'created_at' => now(), 'updated_at' => now()]);
        $user = User::factory()->create(['dress_1' => $ware]);
        DB::table('packs')->insert([
            'user_id' => $user->id, 'type' => 4, 'target_id' => $ware, 'is_used' => 1, 'using' => 1, 'get_type' => 4, 'num' => 1,
            'expire' => time() + 864000, 'days' => 10, 'created_at' => now(), 'updated_at' => now(),
        ]);

        $card = $this->card(User::findOrFail($user->id));

        $this->assertSame('mf2.png', $card['frame']);
        $this->assertSame($ware, (int) $card['frame_id']);
    }

    public function test_a_user_without_a_frame_has_the_key_with_its_empty_value(): void
    {
        $card = $this->card(User::findOrFail(User::factory()->create()->id));

        $this->assertArrayHasKey('frame', $card);
        $this->assertSame('', $card['frame']);
        $this->assertArrayHasKey('frame_id', $card);
        $this->assertEmpty($card['frame_id']);
    }
}
