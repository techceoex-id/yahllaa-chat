<?php

namespace Modules\Mall\Admin\Actions;

use Carbon\Carbon;
use Modules\Mall\Models\Pack;
use App\Models\User;
use App\Helpers\Common;
use Illuminate\Http\Request;
use Encore\Admin\Facades\Admin;
use Illuminate\Support\Facades\DB;
use App\Facades\CustomNotification;
use Encore\Admin\Actions\RowAction;
use Illuminate\Support\Facades\Auth;
use Illuminate\Database\Eloquent\Model;
use Modules\Mall\Enums\SubTypeMessagesType;
use App\Services\UserCounterServices;
use App\Admin\Actions\Concerns\AnnouncesAfterCommit;
use Illuminate\Support\Facades\Log;

/**
 * Not mounted on any grid, but still reachable through laravel-admin's _handle_action_ endpoint, so it checks the
 * `create-gift-from-the-store` permission in authorize() and in handle(), and keeps to the admin's area.
 * @deprecated Use WareDedicateAction. Kept for VIP 1.1.174 and earlier.
 */
class DedicateAction extends RowAction
{
    use AnnouncesAfterCommit;

    public $name = 'Dedicate';

    public function authorize($user, $model = null): bool
    {
        return self::mayGrant($user);
    }

    private static function mayGrant($user): bool
    {
        return $user !== null && ($user->can('create-gift-from-the-store') || $user->can('*'));
    }

    public function handle(Model $model, Request $request)
    {
        if (! self::mayGrant(Admin::user())) {
            return $this->response()->error(trans('admin.deny'))->refresh();
        }
        // The grant goes to the small id (users.id) typed in the ID field, never to a shown number.
        $userId = \App\Support\Ids::one($request->user_id);
        $user = $userId === null ? null : User::query()->find($userId);
        // the admin's area, as WareDedicateAction keeps to it: a user of another country is not found
        $countryID = Common::filteredAreaIds();
        if ($user && $countryID && ! in_array((int) $user->country_id, array_map('intval', $countryID), true)) {
            $user = null;
        }
        if (!$user) {
            return $this->response()->error(__('mall::dashboard.userNotFound'))->refresh();
        }
        if ($model->getTable() === 'wares') {   // a product of the catalogue (the bag's model, which the base does not name)
            // the product as it is now: one deleted since the grid was drawn is not found
            $ware = app(\Modules\Mall\Contracts\WareCatalog::class)->find((int) $model->getKey());
            // As in WareDedicateAction: a product switched off can be given; a prize-only or VIP-owned one, and a
            // kind the store does not offer, cannot.
            if (! $ware || ! in_array((int) $ware->get_type, [4, 6], true) || ! \Modules\Mall\Services\StoreTypes::isOffered((int) $ware->type)) {
                return $this->response()->error(__('mall::dashboard.wareNotFound'))->refresh();
            }
            // The admin types the days (1 or more) or leaves them empty for the product's own duration. Never 0.
            try {
                $grantDays = \App\Support\DayCount::adminDays($request->days, \Modules\Mall\Support\PackDuration::wareDays($ware));
            } catch (\App\Exceptions\InvalidDurationException $e) {
                return $this->response()->error(__(\App\Support\DayCount::isBlank($request->days) ? 'mall::dashboard.wareHasNoDuration' : 'mall::dashboard.adminDaysInvalid'))->refresh();
            }
            // The one writer of every grant: a pack the user holds is extended under lock.
            $held = Pack::query()->where('user_id', $user->id)->where('target_id', $ware->id)->whereNull('vip_user_id')->first();
            $heldExpire = $held && $held->expire !== null ? (int) $held->expire : null;
            if ($held && ($heldExpire === 0 || ($heldExpire !== null && $heldExpire > now()->timestamp && $ware->expire == 0))) {
                return $this->response()->error(__('mall::dashboard.chickTaken'))->refresh();
            }
            $extended = $held && ($heldExpire === null || $heldExpire > now()->timestamp);

            if (! app(\Modules\Mall\Support\Packs\PackGrant::class)->addWareToUser($user, $ware, $grantDays, null, 'dash-dedicate', 0,
                \Modules\Mall\Services\Wear\WearService::startingAttributes((int) $grantDays, true, (int) $ware->type))) {
                return $this->response()->error(__('mall::dashboard.error'));
            }
            (new UserCounterServices)->eventUser($user,'mybag',1);

            if ($extended) {
                return $this->response()->success(__('mall::dashboard.successful'));   // extending a pack announced nothing before either
            }
            // After the response, because wareVip() ends in a Firebase POST and a dead host would report a committed
            // pack as a failure. Ids and scalars only: the closure is serialized.
            $userId = $user->id;
            $days = $grantDays;
            $name = $ware->name;
            $image = $ware->show_img;

            $this->announceAfterCommit('ware grant', ['user_id' => $userId, 'ware_id' => $ware->id], function () use ($userId, $days, $name, $image) {
                $user = User::find($userId);

                if ($user) {
                    app(\Modules\Mall\Services\PackNotifier::class)->wareVip($user, $days, $name, $image);
                }
            });

            return $this->response()->success(__('mall::dashboard.successful'));
        }
        elseif ($model->getTable() === 'o_vips') {   // a VIP level (the VIP feature's model, which the bag does not name)
            return \App\Support\FeatureCalls::call('vip.dedicate_level', null, $model, $request, $user)
                ?? $this->response()->error(__('mall::dashboard.error'))->refresh();
        } else {
            return $this->response()->error(__('mall::dashboard.error'))->refresh();
        }
    }

    public function form()
    {
        $this->integer('days', 'days')->rules(['nullable', 'integer', 'min:1', 'max:' . \App\Support\DayCount::maxDays()]);
        $this->integer('user_id', __('ID'))->rules(['required', 'integer', 'min:1']);

    }

}
