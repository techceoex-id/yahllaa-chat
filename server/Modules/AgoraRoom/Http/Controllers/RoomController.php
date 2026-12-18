<?php

namespace Modules\AgoraRoom\Http\Controllers;

use Illuminate\Http\Request;
use Illuminate\Routing\Controller;
use Modules\AgoraRoom\Services\RoomService;

class RoomController extends Controller
{
    public function __construct(private readonly RoomService $rooms) {}

    private function userId(Request $request): int
    {
        return (int) $request->user()->id;
    }

    private function ok(array $data)
    {
        return response()->json(['success' => true, 'data' => $data]);
    }

    public function state(Request $request, int $room)
    {
        $model = $this->rooms->room($room);

        return $this->ok($this->rooms->state($model, $this->userId($request)));
    }

    public function join(Request $request, int $room)
    {
        $model = $this->rooms->room($room);
        $uid = $this->userId($request);

        if ($this->rooms->isBanned($room, $uid)) {
            return response()->json(['success' => false, 'message' => 'Kamu diblokir dari room ini.'], 403);
        }

        return $this->ok(array_merge(
            $this->rooms->state($model, $uid),
            ['rtc' => $this->rooms->token($model, $uid)]
        ));
    }

    public function take(Request $request, int $room)
    {
        $request->validate(['position' => 'required|integer|min:1']);
        $model = $this->rooms->room($room);

        return $this->ok($this->rooms->take($model, $this->userId($request), (int) $request->input('position')));
    }

    public function leave(Request $request, int $room)
    {
        $model = $this->rooms->room($room);

        return $this->ok($this->rooms->leave($model, $this->userId($request)));
    }

    public function move(Request $request, int $room)
    {
        $request->validate(['position' => 'required|integer|min:1']);
        $model = $this->rooms->room($room);

        return $this->ok($this->rooms->move($model, $this->userId($request), (int) $request->input('position')));
    }

    public function mute(Request $request, int $room)
    {
        $request->validate(['user_id' => 'required|integer', 'muted' => 'required|boolean']);
        $model = $this->rooms->room($room);

        return $this->ok($this->rooms->mute(
            $model,
            $this->userId($request),
            (int) $request->input('user_id'),
            (bool) $request->input('muted')
        ));
    }

    public function kick(Request $request, int $room)
    {
        $request->validate(['user_id' => 'required|integer', 'seconds' => 'nullable|integer|min:0|max:604800']);
        $model = $this->rooms->room($room);

        return $this->ok($this->rooms->kick(
            $model,
            $this->userId($request),
            (int) $request->input('user_id'),
            (int) ($request->input('seconds') ?? 600)
        ));
    }

    public function addAdmin(Request $request, int $room)
    {
        $request->validate(['user_id' => 'required|integer']);
        $model = $this->rooms->room($room);

        return $this->ok($this->rooms->addAdmin($model, $this->userId($request), (int) $request->input('user_id')));
    }

    public function removeAdmin(Request $request, int $room)
    {
        $request->validate(['user_id' => 'required|integer']);
        $model = $this->rooms->room($room);

        return $this->ok($this->rooms->removeAdmin($model, $this->userId($request), (int) $request->input('user_id')));
    }
}
