<?php

declare(strict_types=1);

namespace Modules\EventWeeklyStar\Http\Controllers;

use App\Http\Controllers\Controller;
use Illuminate\Http\Request;
use Laravel\Sanctum\PersonalAccessToken;
use Modules\EventWeeklyStar\Entities\WeeklyStarEdition;
use Modules\EventWeeklyStar\Services\WeeklyStarService;

class WeeklyStarPageController extends Controller
{
    public function show(Request $request, WeeklyStarService $service)
    {
        $edition = $request->filled('edition')
            ? WeeklyStarEdition::query()->find((int) $request->query('edition'))
            : $service->featuredEdition();

        if (! $edition) {
            abort(404);
        }

        $lang = (string) $request->query('lang', 'id');
        if (! in_array($lang, ['id', 'en', 'ar'], true)) {
            $lang = 'id';
        }
        $rules = $edition->{'rules_' . $lang} ?: ($edition->rules_id ?: $edition->rules_en);

        $sender = $service->rankings($edition, 'sender', 100);
        $receiver = $service->rankings($edition, 'receiver', 100);

        $mySender = null;
        $myReceiver = null;
        $viewer = null;
        $token = (string) $request->query('token', '');
        if ($token !== '') {
            try {
                $pat = PersonalAccessToken::findToken($token);
                $viewer = $pat?->tokenable;
                if ($viewer) {
                    $mySender = $service->userTotal($edition, 'sender', (int) $viewer->id);
                    $myReceiver = $service->userTotal($edition, 'receiver', (int) $viewer->id);
                }
            } catch (\Throwable) {
                $viewer = null;
            }
        }

        return view('event_weekly_star::public.event', [
            'edition' => $edition,
            'rules' => $rules,
            'sender' => $sender,
            'receiver' => $receiver,
            'viewer' => $viewer,
            'mySender' => $mySender,
            'myReceiver' => $myReceiver,
            'lang' => $lang,
        ]);
    }
}
