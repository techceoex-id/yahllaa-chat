<?php

namespace Modules\Mall\Http\Controllers\Api;

use App\Helpers\Common;
use App\Http\Controllers\Controller;
use App\Support\UserInfoSections;
use Illuminate\Http\Request;
use Modules\Mall\Http\Resources\MyStoreResource;

/**
 * GET my-store (the "my store" screen of the app: balances, diamonds, usd, pending earnings). It reads what the
 * scheduled commands last wrote and moves no money. The earnings a feature adds are recomputed by that feature
 * (UserInfoSections::afterLoad('my_store')).
 */
class MyStoreController extends Controller
{
    public function __invoke(Request $request)
    {
        return Common::apiResponse(true, '', new MyStoreResource($this->load($request->user())), 200);
    }

    /** The user with the relations the resource reads (and the features' own sections), so the resource fires no lazy queries. */
    public function load($user)
    {
        $user->loadMissing(UserInfoSections::relationsFor('my_store', []));
        UserInfoSections::loaded('my_store', $user);

        return $user;
    }
}
