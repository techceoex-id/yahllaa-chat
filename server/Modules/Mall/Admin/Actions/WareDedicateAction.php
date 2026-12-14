<?php

namespace Modules\Mall\Admin\Actions;

use Carbon\Carbon;
use App\Models\User;
use App\Helpers\Common;
use Illuminate\Http\Request;
use Encore\Admin\Facades\Admin;
use Encore\Admin\Actions\Action;
use Encore\Admin\Actions\RowAction;
use Illuminate\Support\Facades\Auth;
use Illuminate\Database\Eloquent\Model;
use Modules\Mall\Enums\SubTypeMessagesType;
use App\Services\UserCounterServices;
use App\Admin\Actions\Concerns\AnnouncesAfterCommit;

class WareDedicateAction extends Action
{
    use AnnouncesAfterCommit;

    public $name;
    protected $selector = '.salary_action';
    public $id;


    public function __construct($id = 0)
    {
        $this->name = __('dedicate');
        $this->id = $id;
        parent::__construct();
    }
    /** The action checks the same permission as its page. */
    public function authorize($user, $model = null): bool
    {
        return self::mayGrant($user);
    }

    private static function mayGrant($user): bool
    {
        return $user->can('create-gift-from-the-store') || $user->can('*');
    }

    public function handle(Request $request)
    {
                 $countryID = Common::filteredAreaIds();

        // The grant goes to the number people see in the app (uid, letters allowed), never to a users.id.
        $user = \App\Support\Identity\GiftRecipient::find($request->input('user_uid'));
        if ($user && $countryID && ! in_array((int) $user->country_id, array_map('intval', $countryID), true)) {
            $user = null;
        }

        if (!$user) {
            return $this->response()->error(__('mall::dashboard.userNotFound'))->refresh();
        }

        $ware = app(\Modules\Mall\Contracts\WareCatalog::class)->find((int) $request->input('id'));
        if (!$ware) {
            return $this->response()->error(__('mall::dashboard.wareNotFound'))->refresh();
        }
        // A product that is switched off can be given. A prize-only or VIP-owned one, and a kind the store does not
        // offer, cannot.
        if (! in_array((int) $ware->get_type, [4, 6], true) || ! \Modules\Mall\Services\StoreTypes::isOffered((int) $ware->type)) {
            return $this->response()->error(__('mall::dashboard.wareNotFound'))->refresh();
        }
        // authorize() and handle() ask the same permission.
        if (! self::mayGrant(Admin::user())) {
            return $this->response()->error(trans('admin.deny'))->refresh();
        }
        // The admin types the days (1 or more) or leaves them empty for the product's own duration. Never 0.
        try {
            $grantDays = \App\Support\DayCount::adminDays($request->days, \Modules\Mall\Support\PackDuration::wareDays($ware));
        } catch (\App\Exceptions\InvalidDurationException $e) {
            return $this->response()->error(__(\App\Support\DayCount::isBlank($request->days) ? 'mall::dashboard.wareHasNoDuration' : 'mall::dashboard.adminDaysInvalid'))->refresh();
        }
        // A kind may refuse a gift of its own (its add-on says so).
        $refusal = \Modules\Mall\Services\StoreKindHooks::get($ware->type, 'grantRefusal');
        if ($refusal instanceof \Closure && ($message = $refusal($ware)) !== null) {
            return $this->response()->error($message)->refresh();
        }

        // The one writer of every grant: the pack the user holds is extended under lock. The admin's own columns go
        // on a new pack only.
        if (app(\Modules\Mall\Services\BagDelivery::class)->holdsForGood((int) $user->id, $ware)) {
            return $this->response()->error(__('mall::dashboard.chickTaken'))->refresh();
        }

        // What a new pack starts as is decided by the one writer of is_used.
        $attributes = ['dash_user_id' => auth()->id()] + \Modules\Mall\Services\Wear\WearService::grantAttributes((int) $ware->type, (int) $grantDays);

        if (! app(\Modules\Mall\Support\Packs\PackGrant::class)->addWareToUser($user, $ware, $grantDays, null, 'wares-dash-dedicate', 0, $attributes)) {
            return $this->response()->error(__('mall::dashboard.error'));
        }

        (new UserCounterServices)->eventUser($user, 'mybag', 1);

        // After the response, because wareVip() ends in a Firebase POST and a dead host would report a committed pack
        // as a failure. Ids and scalars only: the closure is serialized.
        $userId = $user->id;
        $recipientName = (string) $user->name;
        $recipientNumber = \App\Support\Identity\UserNumber::hasUid() ? (string) $user->uid : \App\Support\Identity\UserNumber::of($user);
        $days = $grantDays;
        $name = $ware->name;
        $image = $ware->show_img;

        $this->announceAfterCommit('ware grant', ['user_id' => $userId, 'ware_id' => $ware->id], function () use ($userId, $days, $name, $image) {
            $user = User::find($userId);

            if ($user) {
                app(\Modules\Mall\Services\PackNotifier::class)->wareVip($user, $days, $name, $image);
            }
        });

        return $this->response()->success(__('mall::dashboard.successful') . ': ' . $recipientName . ' (' . $recipientNumber . ')');
    }

    public function form()
    {
        $this->hidden('id', __('id'))->attribute('id', 'vid');
        $this->integer('days', __('days'))->rules(['nullable', 'integer', 'min:1', 'max:' . \App\Support\DayCount::maxDays()])->help(__('mall::dashboard.adminDaysHelp'));
        $this->text('user_uid', __('ID'))->rules(['required', 'string', 'max:' . \App\Support\Identity\GiftRecipient::MAX_LENGTH])->help(__('mall::dashboard.giftRecipientHelp'));
    }

    public function html()
    {
        return '<a href="javascript:void(0);" onclick="pu(' . $this->id . ')" class="pnl-btn pnl-btn--sm pnl-btn--secondary salary_action ">' . __('dedicate') . '</a>
<script>
function pu(val) {

  $("#vid").val(val)
}
</script>
';
    }
}
