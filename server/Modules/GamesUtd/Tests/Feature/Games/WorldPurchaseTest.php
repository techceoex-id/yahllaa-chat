<?php

namespace Modules\GamesUtd\Tests\Feature\Games;

use App\Models\User;
use Illuminate\Support\Facades\Cache;
use App\Models\AppFeature;
use Illuminate\Support\Facades\DB;
use Modules\GamesUtd\Entities\GameProviderSetting;
use Modules\GamesUtd\Support\ProviderFields;
use Modules\GamesUtd\Support\WorldGame;
use Modules\GamesUtd\Support\WorldLaunchToken;
use Tests\TestCase;

/**
 * A purchase in the virtual world comes through change-balance with the game id utd_world. It moves the wallet but is
 * not a bet: no row in the games' record. Only the world's own launch token proves the player; a session token, an
 * expired, replaced or removed token and another player's token get 10003 and move nothing. The world only charges
 * (type 2 is refused) and never uses make-up-orders.
 */
class WorldPurchaseTest extends TestCase
{
    private const KEY = 'qa-provider-key';

    /**
     * The world's own key (config games_world.key): valid for the world's game id only, where the provider's key is
     * not valid.
     */
    private const WORLD_KEY = 'qa-world-key-0123456789';

    /** @var int[] */
    private array $userIds = [];

    /** @var string[] */
    private array $orderIds = [];

    protected function setUp(): void
    {
        parent::setUp();
        Cache::flush();
        config(['games_world.key' => self::WORLD_KEY]);
        Cache::forever('game_provider_utd', new GameProviderSetting([
            'provider_code' => 'utd', 'provider_name' => 'UTD Game', 'app_key' => self::KEY, 'is_active' => true,
        ]));
    }

    protected function tearDown(): void
    {
        if ($this->userIds) {
            DB::table('user_coin_logs')->whereIn('user_id', $this->userIds)->delete();
            DB::table('coin_game_users')->whereIn('user_id', $this->userIds)->delete();
            DB::table('f_games_utd__world_launch_tokens')->whereIn('user_id', $this->userIds)->delete();
            DB::table('f_games_utd__world_purchases')->whereIn('user_id', $this->userIds)->delete();
            DB::table('personal_access_tokens')->where('tokenable_type', User::class)->whereIn('tokenable_id', $this->userIds)->delete();
            DB::table('users')->whereIn('id', $this->userIds)->delete();
        }
        foreach ($this->orderIds as $order) {
            DB::table('game_processed_orders')->where('order_id', hash('sha256', $order))->delete();
            DB::table('game_processed_orders')->where('order_id', hash('sha256', 'world|' . $order))->delete();
        }
        Cache::flush();
        parent::tearDown();
    }

    private function player(int $coins = 1000): User
    {
        $u = User::factory()->create();
        DB::table('users')->where('id', $u->id)->update(['coin_balance' => $coins]);
        $this->userIds[] = $u->id;

        return $u;
    }

    private function launchToken(User $u): string
    {
        return WorldLaunchToken::issue($u->id);
    }

    private function expire(string $plain): void
    {
        DB::table('f_games_utd__world_launch_tokens')->where('token_hash', WorldLaunchToken::hash($plain))->update(['expires_at' => now()->subMinute()]);
    }

    /** The world's signature: the fields joined with a bar, the world's key last. */
    private static function worldSign(array $p, ?string $key = null): string
    {
        return md5(implode('|', [$p['orderId'], $p['gameId'], $p['roundId'], $p['uid'], $p['coin'], $p['type'], $p['rewardType'], $p['token'], $p['winId'], $p[ProviderFields::SESSION_REF], $key ?? self::WORLD_KEY]));
    }

    /** An order id as the world makes it, W + a uuid; a fixed one per label, so a test can repeat an order. */
    private static function oid(string $label): string
    {
        $h = md5($label);

        return 'W' . substr($h, 0, 8) . '-' . substr($h, 8, 4) . '-' . substr($h, 12, 4) . '-' . substr($h, 16, 4) . '-' . substr($h, 20, 12);
    }

    private function purchase(User $u, string $token, string $order, int|string $coin, string $gameId = WorldGame::GAME_ID, int $type = 1, bool $raw = false, ?string $signKey = null)
    {
        $order = $raw ? $order : self::oid($order);
        $this->orderIds[] = $order;
        $p = [
            'orderId' => $order, 'gameId' => $gameId, 'roundId' => 'p-' . $order, 'uid' => $u->id,
            'coin' => $coin, 'type' => $type, 'rewardType' => 1, 'token' => $token, 'winId' => '', ProviderFields::SESSION_REF => '0',
        ];
        $p['sign'] = $gameId === WorldGame::GAME_ID ? self::worldSign($p, $signKey) : md5($p['orderId'] . $p['gameId'] . $p['roundId'] . $p['uid'] . $p['coin'] . $p['type']
            . $p['rewardType'] . $p['token'] . $p['winId'] . $p[ProviderFields::SESSION_REF] . self::KEY);

        return $this->postJson('/api/leader-cc-game/change-balance', $p);
    }

    private function balance(User $u): int
    {
        return (int) DB::table('users')->where('id', $u->id)->value('coin_balance');
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:GamesWorld')]
    public function test_a_world_purchase_with_a_launch_token_moves_the_wallet_and_leaves_the_games_record_alone(): void
    {
        $u = $this->player(1000);
        $token = $this->launchToken($u);

        $this->purchase($u, $token, 'w-ok', 400)->assertJsonPath('errorCode', 0)->assertJsonPath('data.coins', 600);

        $this->assertSame(600, $this->balance($u));
        $this->assertSame(0, DB::table('coin_game_users')->where('user_id', $u->id)->count(), 'a purchase is not a bet: nothing for the ranking');
        $this->assertSame(1, DB::table('user_coin_logs')->where('user_id', $u->id)->where('type', 'games_world_purchase')->count(), 'charged under the world own ledger type');
        $this->assertSame(0, DB::table('user_coin_logs')->where('user_id', $u->id)->where('type', 'coin_game')->count(), 'not logged as a game bet');
        $this->assertSame(1, DB::table('f_games_utd__world_purchases')->where('user_id', $u->id)->where('order_hash', hash('sha256', self::oid('w-ok')))->count());
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:GamesWorld')]
    public function test_the_same_order_twice_charges_once(): void
    {
        $u = $this->player(1000);
        $token = $this->launchToken($u);

        $this->purchase($u, $token, 'w-twice', 400)->assertJsonPath('errorCode', 0);
        $this->purchase($u, $token, 'w-twice', 400)->assertJsonPath('errorCode', 0)->assertJsonPath('data.coins', 600);

        $this->assertSame(600, $this->balance($u));
        $this->assertSame(1, DB::table('f_games_utd__world_purchases')->where('user_id', $u->id)->count());
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:GamesWorld')]
    public function test_a_short_balance_is_refused_with_4004_and_nothing_is_kept(): void
    {
        $u = $this->player(300);

        $this->purchase($u, $this->launchToken($u), 'w-short', 400)->assertJsonPath('errorCode', 4004);

        $this->assertSame(300, $this->balance($u));
        $this->assertSame(0, DB::table('f_games_utd__world_purchases')->where('user_id', $u->id)->count());
        $this->assertSame(0, DB::table('user_coin_logs')->where('user_id', $u->id)->where('type', 'games_world_purchase')->count());
        // The refused order is not claimed: it can still be paid once the balance is there.
        DB::table('users')->where('id', $u->id)->update(['coin_balance' => 1000]);
        $this->purchase($u, $this->launchToken($u), 'w-short', 400)->assertJsonPath('errorCode', 0)->assertJsonPath('data.coins', 600);
    }

    public function test_an_amount_that_is_not_a_whole_positive_number_is_refused_before_any_cast(): void
    {
        $u = $this->player(1000);
        $token = $this->launchToken($u);

        foreach (['400.5', '-5', '0', '1e3', 'abc', '+400', '0400'] as $i => $coin) {
            $this->purchase($u, $token, 'w-bad-' . $i, $coin)->assertJsonPath('errorCode', 4005);
        }

        $this->assertSame(1000, $this->balance($u));
        $this->assertSame(0, DB::table('f_games_utd__world_purchases')->where('user_id', $u->id)->count());
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:GamesWorld')]
    public function test_the_wallet_key_alone_stops_a_second_charge_and_a_replay_is_a_success(): void
    {
        $u = $this->player(1000);
        $token = $this->launchToken($u);
        $this->purchase($u, $token, 'w-key', 400)->assertJsonPath('errorCode', 0);

        // The order claim and the world's line are gone; the wallet's key still holds the one charge.
        DB::table('game_processed_orders')->where('order_id', hash('sha256', 'world|' . self::oid('w-key')))->delete();
        DB::table('f_games_utd__world_purchases')->where('order_hash', hash('sha256', self::oid('w-key')))->delete();
        $this->purchase($u, $token, 'w-key', 400)->assertJsonPath('errorCode', 0)->assertJsonPath('data.coins', 600);

        $this->assertSame(600, $this->balance($u));
        $this->assertSame(1, DB::table('user_coin_logs')->where('user_id', $u->id)->where('type', 'games_world_purchase')->count());
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:GamesWorld')]
    public function test_the_world_never_pays_a_player_and_has_no_way_to_refund(): void
    {
        $u = $this->player(1000);
        $token = $this->launchToken($u);
        $this->purchase($u, $token, 'w-pay', 400)->assertJsonPath('errorCode', 0);
        $this->purchase($u, $token, 'w-win', 400, WorldGame::GAME_ID, 2)->assertJsonPath('errorCode', 4005);

        $this->assertSame(600, $this->balance($u));
        $this->assertSame(0, DB::table('user_coin_logs')->where('user_id', $u->id)->where('type', '!=', 'games_world_purchase')->where('type', '!=', 'coin_game')->count(), 'the only line is the purchase');

        // No code of the world credits the wallet.
        $files = array_merge(glob(base_path('Modules/GamesWorld/{Http/Controllers,Providers,Routes}/*.php'), GLOB_BRACE) ?: [], [base_path('Modules/GamesUtd/Support/WorldGame.php'), base_path('Modules/GamesUtd/Support/WorldLaunchToken.php')]);
        foreach ($files as $file) {
            $this->assertStringNotContainsString('credit_coins', (string) file_get_contents($file), $file);
            $this->assertStringNotContainsString('CoinCredit', (string) file_get_contents($file), $file);
        }
    }

    public function test_an_order_id_that_is_not_w_and_a_uuid_is_refused_and_nothing_is_charged(): void
    {
        $u = $this->player(1000);
        $token = $this->launchToken($u);

        foreach (['w-plain', 'W123', 'w' . substr(self::oid('x'), 1), self::oid('x') . 'a', 'W' . strtoupper(substr(self::oid('x'), 1))] as $bad) {
            $this->purchase($u, $token, $bad, 400, WorldGame::GAME_ID, 1, true)->assertJsonPath('errorCode', 4005);
        }

        $this->assertSame(1000, $this->balance($u));
        $this->assertSame(0, DB::table('f_games_utd__world_purchases')->where('user_id', $u->id)->count());
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:GamesWorld')]
    public function test_a_key_that_already_holds_another_amount_is_a_refusal_not_a_success(): void
    {
        $u = $this->player(1000);
        $token = $this->launchToken($u);
        $this->purchase($u, $token, 'w-conflict', 400)->assertJsonPath('errorCode', 0);

        // The same order with another amount, after its claim and line are gone: the wallet's key holds a 400 charge.
        DB::table('game_processed_orders')->where('order_id', hash('sha256', 'world|' . self::oid('w-conflict')))->delete();
        DB::table('f_games_utd__world_purchases')->where('order_hash', hash('sha256', self::oid('w-conflict')))->delete();
        $this->purchase($u, $token, 'w-conflict', 900)->assertJsonPath('errorCode', 4005);

        $this->assertSame(600, $this->balance($u));
        $this->assertSame(1, DB::table('user_coin_logs')->where('user_id', $u->id)->where('type', 'games_world_purchase')->count());
    }

    private function setSwitch(string $slug, bool $open): void
    {
        AppFeature::query()->updateOrCreate(['slug' => $slug], ['status' => $open ? 1 : 0, 'name' => $slug]);
        Cache::forget('app_feature_status_' . $slug);
    }

    /** A call signed the way a provider signs (no bars), with the given key, for any endpoint. */
    private function providerCall(string $path, array $p, string $key = self::KEY)
    {
        $this->orderIds[] = $p['orderId'];
        $p['sign'] = md5($p['orderId'] . $p['gameId'] . $p['roundId'] . $p['uid'] . $p['coin'] . ($p['type'] ?? '') . $p['rewardType'] . ($p['token'] ?? '')
            . ($p['winId'] ?? '') . ($p[ProviderFields::SESSION_REF] ?? '') . $key);

        return $this->postJson('/api/leader-cc-game/' . $path, $p);
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:GamesWorld')]
    public function test_an_order_paid_by_one_player_is_not_a_success_for_another_player_with_a_live_token(): void
    {
        $a = $this->player(1000);
        $b = $this->player(1000);
        $this->purchase($a, $this->launchToken($a), 'x-order', 400)->assertJsonPath('errorCode', 0);

        $this->purchase($b, $this->launchToken($b), 'x-order', 400)->assertJsonPath('errorCode', 4005);

        $this->assertSame(1000, $this->balance($b), 'nothing is charged to B and nothing is claimed for B');
        $this->assertSame(600, $this->balance($a));
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:GamesWorld')]
    public function test_a_replay_with_another_amount_is_a_refusal_not_a_success(): void
    {
        $a = $this->player(1000);
        $token = $this->launchToken($a);
        $this->purchase($a, $token, 'y-order', 400)->assertJsonPath('errorCode', 0);

        $this->purchase($a, $token, 'y-order', 1)->assertJsonPath('errorCode', 4005);

        $this->assertSame(600, $this->balance($a));
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:GamesWorld')]
    public function test_a_paid_order_is_confirmed_after_the_player_enters_again_and_with_no_token_at_all(): void
    {
        $a = $this->player(1000);
        $old = $this->launchToken($a);
        $this->purchase($a, $old, 'z-order', 400)->assertJsonPath('errorCode', 0);
        $this->launchToken($a); // a new entry deletes the old token

        $this->purchase($a, $old, 'z-order', 400)->assertJsonPath('errorCode', 0)->assertJsonPath('data.coins', 600);
        $this->purchase($a, 'not-a-launch-token', 'z-order', 400)->assertJsonPath('errorCode', 0)->assertJsonPath('data.coins', 600);

        $this->assertSame(600, $this->balance($a), 'no second charge');
        $this->assertSame(1, DB::table('user_coin_logs')->where('user_id', $a->id)->where('type', 'games_world_purchase')->count());
        // A different amount, or a new order, still needs a live token.
        $this->purchase($a, 'not-a-launch-token', 'z-order', 399)->assertJsonPath('errorCode', 10003);
        $this->purchase($a, 'not-a-launch-token', 'z-new', 400)->assertJsonPath('errorCode', 10003);
    }

    public function test_the_providers_key_does_not_sign_the_world_and_the_worlds_key_signs_nothing_else(): void
    {
        $a = $this->player(1000);
        $token = $this->launchToken($a);
        $order = self::oid('k-order');
        $this->orderIds[] = $order;
        $p = ['orderId' => $order, 'gameId' => WorldGame::GAME_ID, 'roundId' => 'p', 'uid' => $a->id, 'coin' => 400, 'type' => 1, 'rewardType' => 1, 'token' => $token, 'winId' => '', ProviderFields::SESSION_REF => '0'];

        // The world's game id signed with the provider's key is refused.
        $old = $p + ['sign' => md5($order . WorldGame::GAME_ID . 'p' . $a->id . '400' . '1' . '1' . $token . '' . '0' . self::KEY)];
        $this->postJson('/api/leader-cc-game/change-balance', $old)->assertJsonPath('errorCode', 10004);
        $this->postJson('/api/leader-cc-game/change-balance', $p + ['sign' => self::worldSign($p, self::KEY)])->assertJsonPath('errorCode', 10004);
        // A signature without bars is refused even with the world's key.
        $this->postJson('/api/leader-cc-game/change-balance', $p + ['sign' => md5($order . WorldGame::GAME_ID . 'p' . $a->id . '400' . '1' . '1' . $token . '' . '0' . self::WORLD_KEY)])->assertJsonPath('errorCode', 10004);
        $this->assertSame(1000, $this->balance($a));

        // The world's key on a make-up order for any other game: refused, nothing credited, nothing claimed.
        $m = ['orderId' => self::oid('m-order'), 'gameId' => 'anygame', 'roundId' => 'r', 'uid' => $a->id, 'coin' => 5000000, 'rewardType' => 1, 'winId' => '', ProviderFields::SESSION_REF => ''];
        $this->orderIds[] = $m['orderId'];
        $m['sign'] = md5($m['orderId'] . $m['gameId'] . $m['roundId'] . $m['uid'] . $m['coin'] . $m['rewardType'] . $m['winId'] . $m[ProviderFields::SESSION_REF] . self::WORLD_KEY);
        $this->postJson('/api/leader-cc-game/make-up-orders', $m)->assertJsonPath('errorCode', 10004);
        $this->assertSame(1000, $this->balance($a));
        $this->assertSame(0, DB::table('game_processed_orders')->where('order_id', hash('sha256', $m['orderId']))->count());
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:GamesWorld')]
    public function test_a_make_up_order_cannot_take_a_world_order_id_first(): void
    {
        $a = $this->player(1000);
        $this->providerCall('make-up-orders', ['orderId' => self::oid('n-order'), 'gameId' => 'anygame', 'roundId' => 'r', 'uid' => $a->id, 'coin' => 7, 'rewardType' => 1, 'winId' => '', ProviderFields::SESSION_REF => '']);

        $before = $this->balance($a);
        $this->purchase($a, $this->launchToken($a), 'n-order', 400)->assertJsonPath('errorCode', 0);

        $this->assertSame($before - 400, $this->balance($a), 'the world order is charged: its claim is in its own namespace');
        $this->assertSame(1, DB::table('user_coin_logs')->where('user_id', $a->id)->where('type', 'games_world_purchase')->count());
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:GamesWorld')]
    public function test_with_the_games_utd_switch_closed_the_whole_add_on_answers_404_and_nothing_moves(): void
    {
        $a = $this->player(1000);
        $token = $this->launchToken($a);
        $this->purchase($a, $token, 'g-order', 400)->assertJsonPath('errorCode', 0);
        $this->setSwitch('games_utd', false);
        try {
            // The switch of games_utd closes the route: the answer is the platform's not-found with no errorCode, for
            // a paid order and for a new one alike. Nothing is charged, and the world repeats an unknown order with
            // the same id.
            foreach (['g-order' => 400, 'g-new' => 100] as $label => $coin) {
                $res = $this->purchase($a, $token, $label, $coin);
                $res->assertStatus(404)->assertJsonPath('success', false)->assertJsonPath('code', 'common.not_found');
                $this->assertNull($res->json('errorCode'), $label);
            }
        } finally {
            $this->setSwitch('games_utd', true);
        }
        $this->assertSame(600, $this->balance($a), 'nothing was charged while it was closed');
        $this->assertSame(1, DB::table('user_coin_logs')->where('user_id', $a->id)->where('type', 'games_world_purchase')->count());
        // Open again: the paid order is answered as a success and the new one is charged.
        $this->purchase($a, $token, 'g-order', 400)->assertJsonPath('errorCode', 0)->assertJsonPath('data.coins', 600);
        $this->purchase($a, $token, 'g-new', 100)->assertJsonPath('errorCode', 0)->assertJsonPath('data.coins', 500);
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:GamesWorld')]
    public function test_with_the_inner_games_switch_closed_a_new_world_order_is_refused_and_a_paid_repeat_still_answers(): void
    {
        $a = $this->player(1000);
        $token = $this->launchToken($a);
        $this->purchase($a, $token, 'i-order', 400)->assertJsonPath('errorCode', 0);
        $this->setSwitch('games', false);
        try {
            // Closing `games` does not close the route, so the provider can settle. A NEW world order is refused
            // (4004, nothing charged), and a repeat of a paid order is still a success.
            $this->purchase($a, $token, 'i-new', 100)->assertJsonPath('errorCode', 4004);
            $this->purchase($a, $token, 'i-order', 400)->assertJsonPath('errorCode', 0)->assertJsonPath('data.coins', 600);
        } finally {
            $this->setSwitch('games', true);
        }
        $this->assertSame(600, $this->balance($a), 'only the first order was charged');
        $this->assertSame(1, DB::table('user_coin_logs')->where('user_id', $a->id)->where('type', 'games_world_purchase')->count());
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:GamesWorld')]
    public function test_with_games_world_closed_a_world_purchase_is_a_clear_refusal_not_a_server_error(): void
    {
        $a = $this->player(1000);
        $token = $this->launchToken($a);
        $this->setSwitch('games_world', false);
        try {
            $res = $this->purchase($a, $token, 'c-order', 100);
            $this->assertSame(4004, $res->json('errorCode'));
        } finally {
            $this->setSwitch('games_world', true);
        }
        $this->assertSame(1000, $this->balance($a));
        $this->assertSame(0, DB::table('f_games_utd__world_purchases')->where('user_id', $a->id)->count());
        // The refused order is not claimed: it can be paid once the world is open.
        $this->purchase($a, $token, 'c-order', 100)->assertJsonPath('errorCode', 0);
    }

    /**
     * Without the world add-on the wallet does not know the charge reason: the answer is a clear refusal (4004),
     * nothing is charged and the order is not taken.
     */
    #[\PHPUnit\Framework\Attributes\Group('without:GamesWorld')]
    public function test_without_the_world_installed_a_signed_world_purchase_is_a_clear_refusal_and_moves_nothing(): void
    {
        $this->assertArrayNotHasKey('games_world', \App\Support\FeatureSwitch::manifests(), 'this test is the server without the world');
        $u = $this->player(1000);
        $token = $this->launchToken($u);

        $this->purchase($u, $token, 'no-world', 100)->assertOk()->assertJsonPath('errorCode', 4004);

        $this->assertSame(1000, $this->balance($u));
        $this->assertSame(0, DB::table('user_coin_logs')->where('user_id', $u->id)->count(), 'no ledger line');
        $this->assertSame(0, DB::table('f_games_utd__world_purchases')->where('user_id', $u->id)->count(), 'no purchase line');
        $this->assertSame(0, DB::table('game_processed_orders')->where('order_id', hash('sha256', 'world|' . self::oid('no-world')))->count(), 'the order is not taken');
    }

    public function test_the_player_must_be_a_plain_whole_number_in_the_world_call(): void
    {
        $a = $this->player(1000);
        $token = $this->launchToken($a);

        foreach (['0' . $a->id, $a->id . 'abc', '-' . $a->id, $a->id . '.0', '+' . $a->id, ''] as $i => $uid) {
            $p = ['orderId' => self::oid('u-' . $i), 'gameId' => WorldGame::GAME_ID, 'roundId' => 'p', 'uid' => $uid, 'coin' => 100, 'type' => 1, 'rewardType' => 1, 'token' => $token, 'winId' => '', ProviderFields::SESSION_REF => '0'];
            $this->orderIds[] = $p['orderId'];
            $this->postJson('/api/leader-cc-game/change-balance', $p + ['sign' => self::worldSign($p)])->assertJsonPath('errorCode', 4005);
        }
        $this->assertSame(1000, $this->balance($a));
    }

    public function test_the_middleware_never_hands_the_exception_text_to_the_caller(): void
    {
        $source = (string) file_get_contents(base_path('Modules/GamesUtd/Http/Middleware/VerifyLeaderCCMiddleWare.php'));

        $this->assertStringNotContainsString("'details'", $source);
        $this->assertStringContainsString("Log::error('leader-cc middleware failed'", $source);
    }

    public function test_a_session_token_cannot_use_the_world_game_id(): void
    {
        $u = $this->player(1000);

        $this->purchase($u, $u->createToken('session')->plainTextToken, 'w-session', 400)->assertJsonPath('errorCode', 10003);

        $this->assertSame(1000, $this->balance($u));
    }

    public function test_a_sanctum_token_with_the_world_ability_is_not_a_launch_token(): void
    {
        $u = $this->player(1000);

        $this->purchase($u, $u->createToken('world', ['world'], now()->addMinutes(5))->plainTextToken, 'w-sanctum', 400)->assertJsonPath('errorCode', 10003);

        $this->assertSame(1000, $this->balance($u));
    }

    public function test_an_expired_launch_token_is_refused(): void
    {
        $u = $this->player(1000);
        $token = $this->launchToken($u);
        $this->expire($token);

        $this->purchase($u, $token, 'w-expired', 400)->assertJsonPath('errorCode', 10003);

        $this->assertSame(1000, $this->balance($u));
    }

    public function test_a_launch_token_of_another_player_is_refused(): void
    {
        $u = $this->player(1000);
        $other = $this->player(1000);

        $this->purchase($u, $this->launchToken($other), 'w-other', 400)->assertJsonPath('errorCode', 10003);

        $this->assertSame(1000, $this->balance($u));
        $this->assertSame(1000, $this->balance($other));
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:GamesWorld')]
    public function test_a_replaced_launch_token_stops_working_at_once(): void
    {
        $u = $this->player(1000);
        $old = $this->launchToken($u);
        $this->purchase($u, $old, 'w-before', 100)->assertJsonPath('errorCode', 0);

        $new = $this->launchToken($u);

        $this->purchase($u, $old, 'w-after', 100)->assertJsonPath('errorCode', 10003);
        $this->purchase($u, $new, 'w-after-new', 100)->assertJsonPath('errorCode', 0);
        $this->assertSame(800, $this->balance($u));
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:GamesWorld')]
    public function test_a_removed_launch_token_is_not_kept_alive_by_a_cache(): void
    {
        $u = $this->player(1000);
        $token = $this->launchToken($u);
        $this->purchase($u, $token, 'w-live', 100)->assertJsonPath('errorCode', 0);

        DB::table('f_games_utd__world_launch_tokens')->where('user_id', $u->id)->delete();

        $this->purchase($u, $token, 'w-gone', 100)->assertJsonPath('errorCode', 10003);
        $this->assertSame(900, $this->balance($u));
    }

    public function test_a_launch_token_does_not_open_a_normal_game(): void
    {
        $u = $this->player(1000);

        $this->purchase($u, $this->launchToken($u), 'w-game', 100, '101')->assertJsonPath('errorCode', 10003);

        $this->assertSame(1000, $this->balance($u));
    }

    public function test_the_world_game_id_is_matched_exactly_so_a_capitalised_one_is_an_ordinary_game(): void
    {
        $this->assertFalse(WorldGame::is('UTD_WORLD'));
        $this->assertFalse(WorldGame::is('Utd_World'));

        // An ordinary game: a session token proves the player, and the bet goes into the games' record.
        $u = $this->player(1000);
        $this->purchase($u, $u->createToken('session')->plainTextToken, 'w-caps', 100, 'UTD_WORLD')->assertJsonPath('errorCode', 0);
        $this->assertSame(900, $this->balance($u));
        $this->assertSame(1, DB::table('coin_game_users')->where('user_id', $u->id)->count(), 'a capitalised id is not the world: it is in the ranking');
        $this->assertSame(0, DB::table('f_games_utd__world_purchases')->where('user_id', $u->id)->count());

        // The world's launch token does not open it.
        $v = $this->player(1000);
        $this->purchase($v, $this->launchToken($v), 'w-caps-token', 100, 'UTD_WORLD')->assertJsonPath('errorCode', 10003);
        $this->assertSame(1000, $this->balance($v));
    }

    public function test_the_world_cannot_add_coins_with_a_win(): void
    {
        $u = $this->player(1000);

        $this->purchase($u, $this->launchToken($u), 'w-win', 500, WorldGame::GAME_ID, 2)->assertJsonPath('errorCode', 4005);

        $this->assertSame(1000, $this->balance($u));
        $this->assertSame(0, DB::table('f_games_utd__world_purchases')->where('user_id', $u->id)->count());
    }

    public function test_make_up_orders_refuses_the_world_game_id_and_moves_nothing(): void
    {
        $u = $this->player(1000);
        $order = 'w-makeup';
        $this->orderIds[] = $order;
        $p = ['orderId' => $order, 'gameId' => WorldGame::GAME_ID, 'roundId' => 'r-' . $order, 'uid' => $u->id, 'coin' => 400, 'rewardType' => 1, 'winId' => '', ProviderFields::SESSION_REF => ''];
        $p['sign'] = md5($p['orderId'] . $p['gameId'] . $p['roundId'] . $p['uid'] . $p['coin'] . $p['rewardType'] . $p['winId'] . $p[ProviderFields::SESSION_REF] . self::KEY);

        $this->postJson('/api/leader-cc-game/make-up-orders', $p)->assertJsonPath('errorCode', 4006);

        $this->assertSame(1000, $this->balance($u));
        $this->assertSame(0, DB::table('game_processed_orders')->where('order_id', hash('sha256', $order))->count());
        $this->assertSame(0, DB::table('coin_game_users')->where('user_id', $u->id)->count());
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:GamesWorld')]
    public function test_a_retry_of_a_paid_order_with_an_expired_token_answers_the_balance_and_moves_nothing(): void
    {
        $u = $this->player(1000);
        $token = $this->launchToken($u);
        $this->purchase($u, $token, 'w-retry', 400)->assertJsonPath('errorCode', 0);
        $this->expire($token);

        $this->purchase($u, $token, 'w-retry', 400)->assertJsonPath('errorCode', 0)->assertJsonPath('data.coins', 600);

        $this->assertSame(600, $this->balance($u));
        // A NEW order with the same expired token is still refused.
        $this->purchase($u, $token, 'w-retry-new', 400)->assertJsonPath('errorCode', 10003);
        $this->assertSame(600, $this->balance($u));
    }

    #[\PHPUnit\Framework\Attributes\Group('needs:GamesWorld')]
    public function test_a_retry_of_an_order_paid_by_someone_else_is_refused_even_with_an_expired_token(): void
    {
        $a = $this->player(1000);
        $b = $this->player(1000);
        $this->purchase($a, $this->launchToken($a), 'w-a-order', 400)->assertJsonPath('errorCode', 0);
        $bToken = $this->launchToken($b);
        $this->expire($bToken);

        $this->purchase($b, $bToken, 'w-a-order', 400)->assertJsonPath('errorCode', 10003);

        $this->assertSame(1000, $this->balance($b));
    }

    /**
     * An empty GAMES_WORLD_KEY (the default), or one under 16 characters, is no key: a call signed with it is refused
     * and moves nothing.
     */
    #[\PHPUnit\Framework\Attributes\Group('needs:GamesWorld')]
    public function test_an_empty_or_short_world_key_is_no_key_so_a_call_signed_with_it_moves_nothing(): void
    {
        foreach (['', str_repeat('k', 15)] as $i => $key) {
            config(['games_world.key' => $key]);
            $u = $this->player(1000);

            $this->purchase($u, $this->launchToken($u), 'w-weak-key-' . $i, 400, signKey: $key)
                ->assertJsonPath('errorCode', 4005)->assertJsonPath('errorMsg', 'Game is not active now');

            $this->assertSame(1000, $this->balance($u), 'key of ' . strlen($key) . ' characters: nothing charged');
            $this->assertSame(0, DB::table('user_coin_logs')->where('user_id', $u->id)->count(), 'key of ' . strlen($key) . ' characters: no coin log line');
            $this->assertSame(0, DB::table('f_games_utd__world_purchases')->where('user_id', $u->id)->count(), 'key of ' . strlen($key) . ' characters: no world purchase line');
        }

        // 16 characters is the shortest key that counts.
        $key = str_repeat('k', 16);
        config(['games_world.key' => $key]);
        $u = $this->player(1000);
        $this->purchase($u, $this->launchToken($u), 'w-key-16', 400, signKey: $key)->assertJsonPath('errorCode', 0);
        $this->assertSame(600, $this->balance($u));
    }

    /**
     * The world's signature is checked before its token and before the paid-order lookup, so a caller without the key
     * learns nothing about either.
     */
    #[\PHPUnit\Framework\Attributes\Group('needs:GamesWorld')]
    public function test_the_world_signature_is_checked_before_the_token_and_the_paid_order_lookup(): void
    {
        $u = $this->player(1000);
        $token = $this->launchToken($u);
        $this->purchase($u, $token, 'w-sign-first', 400)->assertJsonPath('errorCode', 0);
        $this->expire($token);
        $wrong = 'not-the-world-key-0123';

        // A made-up token with a wrong signature: 10004, not 10003.
        $this->purchase($u, $token, 'w-sign-new', 400, signKey: $wrong)->assertJsonPath('errorCode', 10004);
        $this->purchase($u, 'not-a-launch-token', 'w-sign-new', 400, signKey: $wrong)->assertJsonPath('errorCode', 10004);
        // A repeat of the paid order, or another amount on it, with a wrong signature: 10004 either way.
        $this->purchase($u, $token, 'w-sign-first', 400, signKey: $wrong)->assertJsonPath('errorCode', 10004);
        $this->purchase($u, $token, 'w-sign-first', 399, signKey: $wrong)->assertJsonPath('errorCode', 10004);

        // Signed with the world's key the same calls answer as before.
        $this->purchase($u, $token, 'w-sign-new', 400)->assertJsonPath('errorCode', 10003);
        $this->purchase($u, $token, 'w-sign-first', 399)->assertJsonPath('errorCode', 10003);
        $this->purchase($u, $token, 'w-sign-first', 400)->assertJsonPath('errorCode', 0)->assertJsonPath('data.coins', 600);
        $this->assertSame(600, $this->balance($u));
    }
}
