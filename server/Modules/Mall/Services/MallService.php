<?php

namespace Modules\Mall\Services;

use Modules\Mall\Contracts\WareCatalog;
use App\Exceptions\InvalidDurationException;
use Modules\Mall\Exceptions\PackChangedDuringPurchaseException;
use App\Helpers\Common;
use App\Domain\Repositories\UserRepository;
use Exception;
use Illuminate\Support\Collection;
use App\Services\UserCounterServices;
use Modules\Mall\Exceptions\InsufficientBalanceException;
use Modules\Mall\Support\StorePayment;

/**
 * The store: what is on sale, and the purchase. A purchase is validated here, the payer is charged through
 * StorePayment (the wallet's calls), and what was sold is handed to the bag through the BagDelivery port inside the
 * same transaction. The store never reads or writes a pack. With no wallet nothing is sold.
 */
class MallService
{
    public function __construct(
        private readonly BagDelivery $bag,
        private readonly WareCatalog $catalog,
        private readonly UserRepository $userRepository,
    ) {}

    public function getWares($userId, $type)
    {
        // A kind that is switched off is not listed; what users already own of it stays in their bag.
        if (StoreTypes::isStopped($type)) {
            return collect();
        }

        return $this->onSale($type);
    }

    public function getAllWares($type, $userId = null)
    {
        // The padding and wabble lists are store lists too: a switched-off kind is not listed.
        if (StoreTypes::isStopped($type)) {
            return collect();
        }

        return $this->catalog->ofType((int) $type)->get();
    }

    /** the wares of one kind a user can buy now: enabled, bought with coins (4) or gifted from the store (6); a kind's add-on narrows and decorates the list */
    private function onSale($type): Collection
    {
        $wares = $this->catalog->onSale((int) $type);
        $wares = StoreKindHooks::apply($type, 'listing', $wares);

        return StoreKindHooks::apply($type, 'decorate', $wares->get());
    }

    private function forSale($wareId): ?\Illuminate\Database\Eloquent\Model
    {
        return $this->catalog->forSale((int) $wareId);
    }

    public function buyWares($user, $wareId, $quantity)
    {
        if (! StorePayment::open()) {
            return $this->paymentClosedResponse();
        }

        // A ware id is a whole number and nothing else: '12abc', ' 12', [12] and '12.0' are refused.
        $wareId = \App\Support\Ids::one($wareId);
        if ($wareId === null) {
            return Common::apiResponse(0, 'invalid ware id', null, 422);
        }

        $ware = $this->forSale($wareId);

        if (!$ware) return Common::apiResponse(0, 'item not found or not for sale', null, 404);

        if ($refusal = $this->refusalForWare($ware, $quantity, (int) $user->id)) {
            return $refusal;
        }

        $totalPrice = $ware->price * $quantity;
        if (($balance = StorePayment::balance($user)) < $totalPrice) return StorePayment::insufficient((int) $totalPrice, $balance);

        if (! $this->bag->accepts((int) $user->id, $ware, $quantity)) {
            return Common::apiResponse(0, 'you have this item in your pack no need to buy it', null, 405);
        }

        return $this->place($user, (int) $user->id, null, $ware, $quantity, $totalPrice);
    }

    public function sendWare($auth, $wareId, $userId, $quantity)
    {
        if (! StorePayment::open()) {
            return $this->paymentClosedResponse();
        }

        // Whole-number ids only, for the receiver and the ware alike.
        $userId = \App\Support\Ids::one($userId);
        $wareId = \App\Support\Ids::one($wareId);
        if ($userId === null || $wareId === null) {
            return Common::apiResponse(0, 'invalid ware or receiver id', null, 422);
        }

        $toUser = $this->userRepository->findById($userId);
        if (!$toUser) return Common::apiResponse(0, 'receiver user not found', null, 404);

        $ware = $this->forSale($wareId);

        if (!$ware) return Common::apiResponse(0, 'item not found or not for sale', null, 404);

        // The level gate, checked against the receiver: $toUser is who ends up holding the item. This also covers a
        // gift to oneself.
        if ($refusal = $this->refusalForWare($ware, $quantity, (int) $toUser->id)) {
            return $refusal;
        }

        $totalPrice = $ware->price * $quantity;
        if (($balance = StorePayment::balance($auth)) < $totalPrice) return StorePayment::insufficient((int) $totalPrice, $balance);

        if (! $this->bag->accepts((int) $toUser->id, $ware, $quantity)) {
            return Common::apiResponse(0, 'you have this item in your pack no need to buy it', null, 405);
        }

        return $this->place($auth, (int) $toUser->id, (int) $auth->id, $ware, $quantity, $totalPrice);
    }

    /**
     * What a purchase of $ware is refused for before any coin moves, in the order the purchase has always checked it - the answer, or null.
     * $quantity comes back as the whole number the rule makes of it (the caller keeps charging by that).
     */
    private function refusalForWare(\Illuminate\Database\Eloquent\Model $ware, mixed &$quantity, int $holderId)
    {
        // A switched-off kind is not sold, to oneself or as a gift; nor is a kind the store does not know.
        if (! StoreTypes::isSold($ware->type)) {
            return Common::apiResponse(0, 'this kind of item is not on sale', null, 422);
        }

        // A product with no positive duration is not for sale: it would be granted for ever. Refused before any coin
        // moves.
        if (! \Modules\Mall\Support\PackDuration::wareIsGrantable($ware)) {
            \Log::error('MallService: ware refused, no duration', ['ware_id' => $ware->id, 'expire' => $ware->expire]);
            return Common::apiResponse(0, 'item not found or not for sale', null, 404);
        }

        // A quantity is a whole number of units; the duration is units x the product's own.
        $quantity = \Modules\Mall\Support\PackDuration::wholeQuantity($quantity);
        if ($quantity === null) {
            return Common::apiResponse(0, 'the quantity must be a whole number of at least 1', null, 422);
        }

        // A kind says how many units one purchase of it may carry (StoreKindHooks maxQuantity: [units, refusal
        // text]).
        $limit = StoreKindHooks::get($ware->type, 'maxQuantity');
        if (is_array($limit) && $quantity > $limit[0]) {
            return Common::apiResponse(0, $limit[1], null, 422);
        }

        // More units than the ceiling allows can never be granted in full. Refused before any day count or price is
        // multiplied, so a free product cannot overflow an int.
        if (! \Modules\Mall\Support\PackDuration::wareQuantityFits($ware, $quantity)) {
            return Common::apiResponse(0, \Modules\Mall\Support\PackDuration::purchaseRefusalMessage($quantity), null, 405);
        }

        return WareLevelGate::refusal($holderId, $ware);
    }

    /**
     * The purchase, in one transaction: the payer is charged first, the bag takes the item, the ledger line is
     * written. A refusal of the bag rolls the coins back; the catches sit outside, after the rollback.
     *
     * @param  int|null  $senderId  the payer when the item is a gift to $ownerId; null when the payer buys for himself
     */
    private function place($payer, int $ownerId, ?int $senderId, \Illuminate\Database\Eloquent\Model $ware, int $quantity, $totalPrice)
    {
        $isGift = $senderId !== null;
        $chargeKey = 'store:' . \Illuminate\Support\Str::uuid();

        try {
            $this->bag->transaction($ware, function () use ($chargeKey, $payer, $ownerId, $senderId, $ware, $quantity, $totalPrice, $isGift) {
                $ledgerId = $this->charge($payer, $ware, (int) $totalPrice, ! $isGift, $chargeKey);

                $bagRowId = $this->bag->deliver($ownerId, $ware, $quantity, $totalPrice, $isGift ? 'send-ware' : 'buy-ware', $senderId);

                // The wealth exp of the payer, one award per purchase, after the commit: a failure of it never undoes
                // a paid purchase. 0 when the levels feature is not installed.
                if (! $isGift) {
                    $key = 'mall:' . ($ledgerId ?? 'bag' . $bagRowId);
                    $buyerId = (int) $payer->id;
                    \App\Support\AfterCommit::guarded(
                        fn () => \App\Support\FeatureCalls::call('levels.award_exp', 0, $buyerId, 'wealth', 'mall.purchase', (int) $totalPrice, $key),
                        'MallService: levels.award_exp failed after a purchase',
                        ['user_id' => $buyerId, 'key' => $key]
                    );
                }
            });
        } catch (PackChangedDuringPurchaseException $exception) {
            return $this->packChangedResponse();
        } catch (InsufficientBalanceException $exception) {
            // The same answer as the balance gate above, for a balance that dropped after the gate ran.
            return StorePayment::insufficient($exception->required, $exception->available);
        } catch (InvalidDurationException $exception) {
            return Common::apiResponse(0, 'you have this item in your pack no need to buy it', null, 405);
        } catch (Exception $exception) {
            // The safe refusals are handled above; anything else (a QueryException, ...) is logged and never put in
            // the response.
            if (get_class($exception) !== Exception::class) {
                \Log::error($isGift ? 'MallService::sendWare failed' : 'MallService: purchase failed', [
                    'class' => get_class($exception),
                    'error' => $exception->getMessage(),
                ]);
            }

            if ($isGift) {
                return Common::apiResponse(0, 'an error occurred please try again later!', null, 400);
            }

            return get_class($exception) !== Exception::class
                ? Common::apiResponse(0, __('api_responses.something_went_wrong'), null, 400)
                : Common::apiResponse(0, $exception->getMessage(), null, 400);
        }

        return Common::apiResponse(1, 'success process');
    }

    private function packChangedResponse()
    {
        return Common::apiResponse(0, 'the item changed while you were buying it, nothing was charged, try again', null, 409);
    }

    /**
     * The charge, and the first thing every purchase does. The wallet takes the coins with one conditional statement
     * and writes the ledger line, so a refusal leaves no counter behind and the balance never goes below zero.
     *
     * @return int|null the ledger line of the charge
     */
    private function charge($payer, \Illuminate\Database\Eloquent\Model $ware, int $totalPrice, bool $forSelf, string $key): ?int
    {
        $charge = StorePayment::charge($payer, $totalPrice, (string) $ware->name, $key);
        if ($charge === null) {
            throw new InsufficientBalanceException($totalPrice, StorePayment::balance($payer));
        }

        if ($forSelf) {
            (new UserCounterServices)->eventUser($payer, 'mybag', 1);
        }

        return $charge['ledger_id'];
    }

    private function paymentClosedResponse()
    {
        return Common::apiResponse(0, __('mall::api.paymentClosed'), null, 422);
    }
}
