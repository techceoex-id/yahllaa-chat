<?php

namespace Modules\Mall\Tests\Feature\Store;

use App\Facades\CustomNotification;
use App\Support\FeatureCalls;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Queue;
use Modules\Mall\Models\Pack;
use Modules\Mall\Models\Ware;
use Modules\Mall\Services\MallService;
use Tests\Feature\Regression\RegressionTestCase;

/**
 * The store does not need the wallet. Without it the catalogue shows whole with no price and nothing can be bought
 * or sent; with it the purchase charges through the wallet's calls and nothing else.
 */
class StorePaymentTest extends RegressionTestCase
{
    use \Modules\Mall\Tests\Support\FakesTheWallet;

    protected function setUp(): void
    {
        parent::setUp();
        Queue::fake();
        Http::fake();
        CustomNotification::spy();
        DB::table('app_features')->updateOrInsert(['slug' => 'mall'], ['status' => 1]);
        \App\Support\FeatureSwitch::flush();
        FeatureCalls::flush();
    }

    private function ware(int $price = 100): Ware
    {
        return Ware::query()->create([
            'name' => 'QA-pay-' . uniqid(), 'enable' => 1, 'level' => 0, 'exp' => 0, 'type' => 4, 'get_type' => 4,
            'price' => $price, 'expire' => 7, 'num' => 1,
        ]);
    }

    public function test_without_the_wallet_the_catalogue_has_no_price(): void
    {
        $ware = $this->ware();
        $user = $this->makeUser();
        $this->giveCoins($user, 1000);

        \Laravel\Sanctum\Sanctum::actingAs($user);
        $row = $this->getJson('/api/mall/wares?type=4')->assertOk()->json('data');
        $row = collect($row)->firstWhere('id', $ware->id);

        $this->assertSame($ware->id, $row['id']);
        $this->assertArrayNotHasKey('price', $row);
    }

    public function test_without_the_wallet_buy_and_send_are_refused_and_nothing_is_written(): void
    {
        $ware = $this->ware();
        $buyer = $this->makeUser();
        $this->giveCoins($buyer, 1000);
        $other = $this->makeUser();

        $buy = app(MallService::class)->buyWares($buyer, $ware->id, 1);
        $send = app(MallService::class)->sendWare($buyer, $ware->id, $other->id, 1);

        $this->assertSame(422, $buy->getStatusCode());
        $this->assertSame(422, $send->getStatusCode());
        $this->assertSame(__('mall::api.paymentClosed'), $buy->getData(true)['message']);
        $this->assertSame(0, Pack::query()->where('target_id', $ware->id)->count());
        $this->assertSame(1000, $this->coinsOf($buyer));
    }

    public function test_with_the_wallet_the_price_shows_and_a_purchase_charges_through_its_calls(): void
    {
        $this->fakeWallet();
        $ware = $this->ware(100);
        $buyer = $this->makeUser();
        $this->giveCoins($buyer, 1000);

        \Laravel\Sanctum\Sanctum::actingAs($buyer);
        $row = $this->getJson('/api/mall/wares?type=4')->assertOk()->json('data');
        $row = collect($row)->firstWhere('id', $ware->id);
        $response = app(MallService::class)->buyWares($buyer, $ware->id, 2);

        $this->assertSame(100, $row['price']);
        $this->assertSame(200, $response->getStatusCode());
        $this->assertSame(800, $this->coinsOf($buyer));
        $this->assertSame(1, Pack::query()->where('user_id', $buyer->id)->where('target_id', $ware->id)->count());
    }

    public function test_with_the_wallet_a_short_balance_is_refused_with_the_wallets_answer_and_no_pack(): void
    {
        $this->fakeWallet();
        $ware = $this->ware(100);
        $buyer = $this->makeUser();
        $this->giveCoins($buyer, 50);

        $response = app(MallService::class)->buyWares($buyer, $ware->id, 1);

        $this->assertSame(407, $response->getStatusCode());
        $this->assertSame(['success' => false, 'required' => 100, 'available' => 50], $response->getData(true));
        $this->assertSame(0, Pack::query()->where('target_id', $ware->id)->count());
        $this->assertSame(50, $this->coinsOf($buyer));
    }
}
