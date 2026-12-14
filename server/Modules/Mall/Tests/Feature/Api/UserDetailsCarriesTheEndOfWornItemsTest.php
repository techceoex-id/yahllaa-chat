<?php

namespace Modules\Mall\Tests\Feature\Api;

use App\Domain\Repositories\UserRepository;
use App\Http\Resources\Api\V1\UserResource;
use App\Models\User;
use App\Support\FeatureCalls;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

/**
 * `GET users/details` (the V1 user card) says when each worn timed item ends: frame_expire_at (4), bubble_expire_at (5), intro_expire_at (6)
 * and profile_frame_expire_at (28) (the contract: four keys; the VIP icon, the wabble and the hidden country send none). The value is the `expire`
 * of the very pack the look is drawn from (unix seconds, 0 = permanent); a pack that has not started (NULL) or nothing worn = no key.
 * One read for the whole page, whatever the number of users.
 */
class UserDetailsCarriesTheEndOfWornItemsTest extends TestCase
{
    use DatabaseTransactions;

    private const KEYS = [4 => 'frame_expire_at', 5 => 'bubble_expire_at', 6 => 'intro_expire_at', 28 => 'profile_frame_expire_at'];

    protected function setUp(): void
    {
        parent::setUp();
        FeatureCalls::flush();
    }

    protected function tearDown(): void
    {
        FeatureCalls::flush();
        parent::tearDown();
    }

    private function wear(User $user, int $type, ?int $expire, int $used = 1): void
    {
        $ware = (int) DB::table('wares')->insertGetId([
            'name' => 'exp ' . uniqid(), 'type' => $type, 'get_type' => 4, 'price' => 1, 'expire' => 30,
            'img1' => 'qa/a.png', 'img2' => 'qa/b.png', 'show_img' => 'qa/s.png', 'created_at' => now(), 'updated_at' => now(),
        ]);
        DB::table('packs')->insert([
            'user_id' => $user->id, 'type' => $type, 'get_type' => 4, 'target_id' => $ware, 'num' => 1, 'days' => 5,
            'is_read' => 1, 'is_used' => $used, 'using' => $used, 'expire' => $expire,
            'receive_type' => 'wares-dash-dedicate', 'created_at' => now(), 'updated_at' => now(),
        ]);
    }

    /** the cards of these users, as `GET users/details` answers them, and the number of reads of the packs it took */
    private function cards(array $users): array
    {
        $ids = array_map(fn (User $u) => $u->id, $users);
        DB::flushQueryLog();
        DB::enableQueryLog();
        $rows = UserResource::collection(app(UserRepository::class)->getUsersWithDetails($ids))->toArray(Request::create('/'));
        // the reads of the packs: what this key could multiply per user
        $queries = count(array_filter(DB::getQueryLog(), fn ($q) => str_contains($q['query'], '`packs`')));
        DB::disableQueryLog();

        $byId = [];
        foreach ($rows as $row) {
            $byId[(int) $row['id']] = $row;
        }

        return [$byId, $queries];
    }

    private function expireKeys(array $card): array
    {
        return array_intersect_key($card, array_flip(self::KEYS));
    }

    public function test_every_timed_kind_carries_the_end_of_its_worn_pack(): void
    {
        $user = User::factory()->create(['is_logout' => 0]);
        $ends = [];
        foreach (self::KEYS as $type => $key) {
            $ends[$key] = time() + 86400 * $type;
            $this->wear($user, $type, $ends[$key]);
        }

        [$cards] = $this->cards([$user]);

        $this->assertEquals($ends, $this->expireKeys($cards[$user->id]));
    }

    public function test_a_permanent_item_says_zero(): void
    {
        $user = User::factory()->create(['is_logout' => 0]);
        $this->wear($user, 4, 0);

        [$cards] = $this->cards([$user]);

        $this->assertSame(['frame_expire_at' => 0], $this->expireKeys($cards[$user->id]));
    }

    public function test_an_unstarted_pack_and_an_unworn_pack_send_no_key(): void
    {
        $user = User::factory()->create(['is_logout' => 0]);
        $this->wear($user, 4, null);                    // bought, its clock has not started
        $this->wear($user, 5, time() + 3600, 0);        // held, not worn

        [$cards] = $this->cards([$user]);

        $this->assertSame([], $this->expireKeys($cards[$user->id]));
    }

    public function test_the_end_is_that_of_the_pack_the_look_is_drawn_from(): void
    {
        $user = User::factory()->create(['is_logout' => 0]);
        $this->wear($user, 4, time() + 100);
        $newer = time() + 900000;
        $this->wear($user, 4, $newer);                  // worn last: the frame the card shows

        [$cards] = $this->cards([$user]);

        $this->assertSame($newer, $cards[$user->id]['frame_expire_at']);
    }

    public function test_each_user_of_the_page_has_his_own_and_the_queries_do_not_grow(): void
    {
        $few = [];
        foreach ([111, 222] as $i => $add) {
            $u = User::factory()->create(['is_logout' => 0]);
            $this->wear($u, 4, time() + $add * 1000);
            $this->wear($u, 6, time() + $add * 2000);
            $few[] = $u;
        }
        [$cards, $fewQueries] = $this->cards($few);
        foreach ($few as $i => $u) {
            $add = [111, 222][$i];
            $this->assertEqualsWithDelta(time() + $add * 1000, $cards[$u->id]['frame_expire_at'], 5);
            $this->assertEqualsWithDelta(time() + $add * 2000, $cards[$u->id]['intro_expire_at'], 5);
        }

        $many = [];
        for ($i = 0; $i < 12; $i++) {
            $u = User::factory()->create(['is_logout' => 0]);
            $this->wear($u, 4, time() + 1000 + $i);
            $this->wear($u, 28, 0);
            $many[] = $u;
        }
        [$cards, $manyQueries] = $this->cards($many);
        $this->assertGreaterThan(0, $manyQueries);

        $this->assertCount(12, $cards);
        $this->assertSame($fewQueries, $manyQueries, 'the end of the worn items costs no read of the packs per user');
        foreach ($many as $i => $u) {
            $this->assertSame(['frame_expire_at', 'profile_frame_expire_at'], array_keys($this->expireKeys($cards[$u->id])));
            $this->assertSame(0, $cards[$u->id]['profile_frame_expire_at']);
        }
    }
}
