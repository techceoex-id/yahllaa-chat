<?php

declare(strict_types=1);

namespace Modules\FamilyCenter\Http\Controllers\Api;

use App\Helpers\Common;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Routing\Controller;
use Modules\FamilyCenter\Entities\Family;
use Modules\FamilyCenter\Entities\FamilyJoinRequest;
use Modules\FamilyCenter\Entities\FamilyMember;
use Modules\FamilyCenter\Exceptions\FamilyException;
use Modules\FamilyCenter\Services\FamilyCenterService;

class FamilyController extends Controller
{
    private function actor(Request $request): ?User
    {
        $user = $request->user();

        return $user instanceof User ? $user : null;
    }

    private function fail(string $message): JsonResponse
    {
        return Common::apiResponse(false, $message);
    }

    public function config(Request $request): JsonResponse
    {
        $user = $this->actor($request);

        return Common::apiResponse(true, 'successfully', FamilyCenterService::configPayload($user?->id));
    }

    public function index(Request $request): JsonResponse
    {
        $user = $this->actor($request);
        $viewerId = $user?->id;
        $q = trim((string) $request->query('q', ''));
        $page = max(1, (int) $request->query('page', 1));
        $perPage = 20;

        $query = Family::query()->with(['owner', 'level'])->withCount('members');
        if ($q !== '') {
            $query->where(function ($sub) use ($q): void {
                $sub->where('name', 'like', '%' . $q . '%')
                    ->orWhere('intro', 'like', '%' . $q . '%');
            });
        }
        $total = (clone $query)->count();
        $families = $query->orderByDesc('experience')->orderByDesc('id')
            ->forPage($page, $perPage)->get()
            ->map(fn (Family $f): array => FamilyCenterService::familyPayload($f, $viewerId))
            ->values()->all();

        return Common::apiResponse(true, 'successfully', [
            'families' => $families,
            'page' => $page,
            'per_page' => $perPage,
            'total' => $total,
            'has_more' => $page * $perPage < $total,
        ]);
    }

    public function ranking(Request $request): JsonResponse
    {
        $user = $this->actor($request);
        $period = (string) $request->query('period', 'week');
        if (! in_array($period, ['day', 'week', 'month'], true)) {
            $period = 'week';
        }

        return Common::apiResponse(true, 'successfully', [
            'period' => $period,
            'families' => FamilyCenterService::ranking($period, $user?->id),
        ]);
    }

    public function show(Request $request, int $id): JsonResponse
    {
        $user = $this->actor($request);
        $family = Family::query()->with(['owner', 'level', 'members.user'])->withCount('members')->find($id);
        if (! $family) {
            return $this->fail(__('family_center::feature.not_found'));
        }

        return Common::apiResponse(true, 'successfully', [
            'family' => FamilyCenterService::familyPayload($family, $user?->id, true),
        ]);
    }

    public function store(Request $request): JsonResponse
    {
        $user = $this->actor($request);
        if (! $user) {
            return Common::apiResponse(false, 'unauthenticated', null, 401);
        }
        $data = $request->validate([
            'name' => ['required', 'string', 'max:100'],
            'intro' => ['nullable', 'string', 'max:500'],
            'notice' => ['nullable', 'string', 'max:500'],
            'image' => ['nullable', 'file', 'image', 'max:5120'],
        ]);
        if ($request->hasFile('image')) {
            try {
                $data['image'] = Common::upload('families', $request->file('image'));
            } catch (\Throwable) {
                return $this->fail(__('family_center::feature.invalid_image'));
            }
        } else {
            unset($data['image']);
        }
        try {
            $family = FamilyCenterService::create($user, $data);
        } catch (FamilyException $e) {
            return $this->fail($e->getMessage());
        }

        return Common::apiResponse(true, __('family_center::feature.created'), [
            'family' => FamilyCenterService::familyPayload($family, (int) $user->id, true),
        ]);
    }

    public function update(Request $request, int $id): JsonResponse
    {
        $user = $this->actor($request);
        if (! $user) {
            return Common::apiResponse(false, 'unauthenticated', null, 401);
        }
        $data = $request->validate([
            'name' => ['nullable', 'string', 'max:100'],
            'intro' => ['nullable', 'string', 'max:500'],
            'notice' => ['nullable', 'string', 'max:500'],
            'remove_image' => ['nullable', 'boolean'],
            'image' => ['nullable', 'file', 'image', 'max:5120'],
        ]);
        if (! empty($data['remove_image'])) {
            $data['image'] = null;
        } elseif ($request->hasFile('image')) {
            try {
                $data['image'] = Common::upload('families', $request->file('image'));
            } catch (\Throwable) {
                return $this->fail(__('family_center::feature.invalid_image'));
            }
        } else {
            unset($data['image']);
        }
        unset($data['remove_image']);
        try {
            $family = FamilyCenterService::update($user, $id, $data);
        } catch (FamilyException $e) {
            return $this->fail($e->getMessage());
        }

        return Common::apiResponse(true, __('family_center::feature.updated'), [
            'family' => FamilyCenterService::familyPayload($family, (int) $user->id, true),
        ]);
    }

    public function destroy(Request $request, int $id): JsonResponse
    {
        $user = $this->actor($request);
        if (! $user) {
            return Common::apiResponse(false, 'unauthenticated', null, 401);
        }
        try {
            FamilyCenterService::delete($user, $id);
        } catch (FamilyException $e) {
            return $this->fail($e->getMessage());
        }

        return Common::apiResponse(true, __('family_center::feature.deleted'));
    }

    public function join(Request $request, int $id): JsonResponse
    {
        $user = $this->actor($request);
        if (! $user) {
            return Common::apiResponse(false, 'unauthenticated', null, 401);
        }
        try {
            $join = FamilyCenterService::join($user, $id);
        } catch (FamilyException $e) {
            return $this->fail($e->getMessage());
        }

        return Common::apiResponse(true, __('family_center::feature.join_requested'), [
            'request_id' => (int) $join->id,
            'status' => 'pending',
        ]);
    }

    public function requests(Request $request, int $id): JsonResponse
    {
        $user = $this->actor($request);
        if (! $user) {
            return Common::apiResponse(false, 'unauthenticated', null, 401);
        }
        $member = FamilyMember::query()->where('family_id', $id)->where('user_id', $user->id)->first();
        if (! $member || ! in_array((int) $member->role, [FamilyMember::ROLE_OWNER, FamilyMember::ROLE_ADMIN], true)) {
            return $this->fail(__('family_center::feature.manager_only'));
        }
        $rows = FamilyJoinRequest::query()->with('user')
            ->where('family_id', $id)
            ->where('status', FamilyJoinRequest::STATUS_PENDING)
            ->orderByDesc('id')->limit(100)->get()
            ->map(fn (FamilyJoinRequest $r): array => array_merge(FamilyCenterService::userSummary($r->user), [
                'request_id' => (int) $r->id,
                'created_at' => $r->created_at?->toIso8601String(),
            ]))->values()->all();

        return Common::apiResponse(true, 'successfully', ['requests' => $rows]);
    }

    public function accept(Request $request, int $requestId): JsonResponse
    {
        $user = $this->actor($request);
        if (! $user) {
            return Common::apiResponse(false, 'unauthenticated', null, 401);
        }
        try {
            $member = FamilyCenterService::accept($user, $requestId);
        } catch (FamilyException $e) {
            return $this->fail($e->getMessage());
        }

        return Common::apiResponse(true, __('family_center::feature.request_accepted'), [
            'member' => array_merge(FamilyCenterService::userSummary($member->user), [
                'role' => 'member',
                'role_value' => FamilyMember::ROLE_MEMBER,
            ]),
        ]);
    }

    public function reject(Request $request, int $requestId): JsonResponse
    {
        $user = $this->actor($request);
        if (! $user) {
            return Common::apiResponse(false, 'unauthenticated', null, 401);
        }
        try {
            FamilyCenterService::reject($user, $requestId);
        } catch (FamilyException $e) {
            return $this->fail($e->getMessage());
        }

        return Common::apiResponse(true, __('family_center::feature.request_rejected'));
    }

    public function leave(Request $request, int $id): JsonResponse
    {
        $user = $this->actor($request);
        if (! $user) {
            return Common::apiResponse(false, 'unauthenticated', null, 401);
        }
        try {
            FamilyCenterService::leave($user, $id);
        } catch (FamilyException $e) {
            return $this->fail($e->getMessage());
        }

        return Common::apiResponse(true, __('family_center::feature.left'));
    }

    public function addMember(Request $request, int $id): JsonResponse
    {
        $user = $this->actor($request);
        if (! $user) {
            return Common::apiResponse(false, 'unauthenticated', null, 401);
        }
        $data = $request->validate(['uid' => ['required', 'string', 'max:100']]);
        try {
            $member = FamilyCenterService::addMember($user, $id, (string) $data['uid']);
        } catch (FamilyException $e) {
            return $this->fail($e->getMessage());
        }

        return Common::apiResponse(true, __('family_center::feature.member_added'), [
            'member' => array_merge(FamilyCenterService::userSummary($member->user), [
                'role' => 'member',
                'role_value' => FamilyMember::ROLE_MEMBER,
            ]),
        ]);
    }

    public function removeMember(Request $request, int $id, int $userId): JsonResponse
    {
        $user = $this->actor($request);
        if (! $user) {
            return Common::apiResponse(false, 'unauthenticated', null, 401);
        }
        try {
            FamilyCenterService::removeMember($user, $id, $userId);
        } catch (FamilyException $e) {
            return $this->fail($e->getMessage());
        }

        return Common::apiResponse(true, __('family_center::feature.member_removed'));
    }

    public function setRole(Request $request, int $id, int $userId): JsonResponse
    {
        $user = $this->actor($request);
        if (! $user) {
            return Common::apiResponse(false, 'unauthenticated', null, 401);
        }
        $data = $request->validate(['role' => ['required', 'string', 'in:admin,member']]);
        $role = $data['role'] === 'admin' ? FamilyMember::ROLE_ADMIN : FamilyMember::ROLE_MEMBER;
        try {
            $member = FamilyCenterService::setRole($user, $id, $userId, $role);
        } catch (FamilyException $e) {
            return $this->fail($e->getMessage());
        }

        return Common::apiResponse(true, __('family_center::feature.role_updated'), [
            'member' => array_merge(FamilyCenterService::userSummary($member->user), [
                'role' => FamilyCenterService::roleName((int) $member->role),
                'role_value' => (int) $member->role,
            ]),
        ]);
    }

    public function report(Request $request, int $id): JsonResponse
    {
        $user = $this->actor($request);
        if (! $user) {
            return Common::apiResponse(false, 'unauthenticated', null, 401);
        }
        $data = $request->validate([
            'reason' => ['required', 'string', 'in:' . implode(',', FamilyCenterService::REPORT_REASONS)],
            'details' => ['nullable', 'string', 'max:500'],
        ]);
        try {
            FamilyCenterService::report($user, $id, (string) $data['reason'], $data['details'] ?? null);
        } catch (FamilyException $e) {
            return $this->fail($e->getMessage());
        }

        return Common::apiResponse(true, __('family_center::feature.reported'));
    }
}
