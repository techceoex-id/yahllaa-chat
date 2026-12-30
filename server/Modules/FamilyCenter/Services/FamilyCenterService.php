<?php

declare(strict_types=1);

namespace Modules\FamilyCenter\Services;

use App\Helpers\Common;
use App\Models\User;
use App\Services\Notifications\Notifier;
use App\Support\Avatar;
use Carbon\Carbon;
use Carbon\CarbonInterface;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Support\Facades\Schema;
use Illuminate\Support\Str;
use Modules\FamilyCenter\Entities\Family;
use Modules\FamilyCenter\Entities\FamilyJoinRequest;
use Modules\FamilyCenter\Entities\FamilyLevel;
use Modules\FamilyCenter\Entities\FamilyMember;
use Modules\FamilyCenter\Entities\FamilyReport;
use Modules\FamilyCenter\Exceptions\FamilyException;
use Modules\Wallet\Enum\UserCoinLogType;
use Modules\Wallet\Exceptions\NotInfMoneyException;
use Modules\Wallet\Services\Ledger\CoinDebit;

final class FamilyCenterService
{
    public const ROLE_OWNER = FamilyMember::ROLE_OWNER;
    public const ROLE_ADMIN = FamilyMember::ROLE_ADMIN;
    public const ROLE_MEMBER = FamilyMember::ROLE_MEMBER;

    public const REPORT_REASONS = ['abuse', 'inappropriate_content', 'fraud', 'spam', 'other'];
    public const REPORT_LIMIT_PER_MINUTE = 10;

    public static function fallbackLevel(): array
    {
        return [
            'id' => null,
            'name' => 'Level 1',
            'icon' => null,
            'background' => null,
            'experience_required' => 0,
            'max_members' => 20,
            'max_admins' => 2,
            'sort' => 0,
        ];
    }

    public static function levelPayload(?FamilyLevel $level): array
    {
        if (! $level) {
            return self::fallbackLevel();
        }

        return [
            'id' => (int) $level->id,
            'name' => (string) $level->name,
            'icon' => (string) ($level->icon ?? ''),
            'icon_url' => $level->icon ? (string) getImagePath((string) $level->icon) : '',
            'background' => (string) ($level->background ?? ''),
            'background_url' => $level->background ? (string) getImagePath((string) $level->background) : '',
            'experience_required' => (int) $level->experience_required,
            'max_members' => max(1, (int) $level->max_members),
            'max_admins' => max(0, (int) $level->max_admins),
            'sort' => (int) $level->sort,
        ];
    }

    public static function currentLevelFor(int $experience): ?FamilyLevel
    {
        $levels = FamilyLevel::query()->orderBy('experience_required')->orderBy('sort')->orderBy('id')->get();
        if ($levels->isEmpty()) {
            return null;
        }
        $current = null;
        foreach ($levels as $level) {
            if ((int) $level->experience_required <= $experience) {
                $current = $level;
            }
        }

        return $current ?? $levels->first();
    }

    public static function nextLevelFor(int $experience): ?FamilyLevel
    {
        return FamilyLevel::query()
            ->where('experience_required', '>', $experience)
            ->orderBy('experience_required')
            ->orderBy('sort')
            ->orderBy('id')
            ->first();
    }

    public static function maxMembers(Family $family): int
    {
        $level = $family->relationLoaded('level') ? $family->level : FamilyLevel::find($family->level_id);
        if (! $level) {
            $level = self::currentLevelFor((int) $family->experience);
        }

        return max(1, (int) ($level?->max_members ?: self::fallbackLevel()['max_members']));
    }

    public static function maxAdmins(Family $family): int
    {
        $level = $family->relationLoaded('level') ? $family->level : FamilyLevel::find($family->level_id);
        if (! $level) {
            $level = self::currentLevelFor((int) $family->experience);
        }

        return max(0, (int) ($level?->max_admins ?? self::fallbackLevel()['max_admins']));
    }

    public static function roleName(int $role): string
    {
        return match ($role) {
            self::ROLE_OWNER => 'owner',
            self::ROLE_ADMIN => 'admin',
            default => 'member',
        };
    }

    public static function userSummary(?User $user): array
    {
        if (! $user) {
            return ['id' => 0, 'name' => '', 'uid' => '', 'image' => '', 'image_url' => ''];
        }
        $avatar = Avatar::of($user);

        return [
            'id' => (int) $user->id,
            'name' => (string) ($user->name ?? ''),
            'uid' => (string) ($user->uid ?? ''),
            'image' => (string) ($avatar ?? ''),
            'image_url' => (string) (getImagePath($avatar) ?? ''),
        ];
    }

    public static function familyPayload(Family $family, ?int $viewerId, bool $detail = false): array
    {
        $family->loadMissing(['owner', 'level', 'members']);
        $level = $family->level ?: self::currentLevelFor((int) $family->experience);
        $next = self::nextLevelFor((int) $family->experience);
        $membership = $viewerId ? FamilyMember::query()->where('family_id', $family->id)->where('user_id', $viewerId)->first() : null;
        $pending = $viewerId ? FamilyJoinRequest::query()
            ->where('family_id', $family->id)
            ->where('user_id', $viewerId)
            ->where('status', FamilyJoinRequest::STATUS_PENDING)
            ->exists() : false;

        $payload = [
            'id' => (int) $family->id,
            'name' => (string) $family->name,
            'intro' => (string) ($family->intro ?? ''),
            'notice' => (string) ($family->notice ?? ''),
            'image' => (string) ($family->image ?? ''),
            'image_url' => $family->image ? (string) getImagePath((string) $family->image) : '',
            'experience' => $membership ? (int) $family->experience : null,
            'level' => self::levelPayload($level),
            'next_level' => $next ? self::levelPayload($next) : null,
            'owner' => self::userSummary($family->owner),
            'member_count' => (int) ($family->members_count ?? $family->members->count()),
            'max_members' => self::maxMembers($family),
            'max_admins' => self::maxAdmins($family),
            'my_role' => $membership ? self::roleName((int) $membership->role) : null,
            'is_member' => $membership !== null,
            'is_owner' => $viewerId !== null && (int) $family->owner_id === $viewerId,
            'join_status' => $membership ? 'member' : ($pending ? 'pending' : 'none'),
            'created_at' => $family->created_at?->toIso8601String(),
        ];

        if ($detail) {
            $payload['members'] = $family->members
                ->sortBy(fn (FamilyMember $m): int => ((int) $m->role * 1000000) + (int) $m->id)
                ->map(fn (FamilyMember $m): array => array_merge(self::userSummary($m->user), [
                    'role' => self::roleName((int) $m->role),
                    'role_value' => (int) $m->role,
                    'joined_at' => $m->joined_at?->toIso8601String() ?? $m->created_at?->toIso8601String(),
                ]))->values()->all();

            if ($membership && in_array((int) $membership->role, [self::ROLE_OWNER, self::ROLE_ADMIN], true)) {
                $payload['requests'] = FamilyJoinRequest::query()
                    ->with('user')
                    ->where('family_id', $family->id)
                    ->where('status', FamilyJoinRequest::STATUS_PENDING)
                    ->orderByDesc('id')
                    ->limit(100)
                    ->get()
                    ->map(fn (FamilyJoinRequest $r): array => array_merge(self::userSummary($r->user), [
                        'request_id' => (int) $r->id,
                        'created_at' => $r->created_at?->toIso8601String(),
                    ]))->values()->all();
            }
        }

        return $payload;
    }

    public static function configPayload(?int $viewerId): array
    {
        $membership = $viewerId ? FamilyMember::query()->where('user_id', $viewerId)->first() : null;
        $levels = FamilyLevel::query()->orderBy('experience_required')->orderBy('sort')->orderBy('id')->get()
            ->map(fn (FamilyLevel $l): array => self::levelPayload($l))->values()->all();
        if ($levels === []) {
            $levels = [self::fallbackLevel()];
        }

        return [
            'family_price' => FamilyCenterSettings::creationPrice(),
            'levels' => $levels,
            'my_family_id' => $membership ? (int) $membership->family_id : null,
            'my_role' => $membership ? self::roleName((int) $membership->role) : null,
            'pending_requests' => $membership && in_array((int) $membership->role, [self::ROLE_OWNER, self::ROLE_ADMIN], true)
                ? FamilyJoinRequest::query()->where('family_id', $membership->family_id)->where('status', FamilyJoinRequest::STATUS_PENDING)->count()
                : 0,
        ];
    }

    public static function create(User $user, array $data): Family
    {
        if (FamilyMember::query()->where('user_id', $user->id)->exists()) {
            throw new FamilyException(__('family_center::feature.already_in_family'));
        }
        $price = FamilyCenterSettings::creationPrice();
        if ($price <= 0) {
            throw new FamilyException(__('family_center::feature.creation_closed'));
        }
        $name = trim((string) ($data['name'] ?? ''));
        if ($name === '' || mb_strlen($name) > 100) {
            throw new FamilyException(__('family_center::feature.name_invalid'));
        }
        if ((int) ($user->coin_balance ?? 0) < $price) {
            throw new FamilyException(__('family_center::feature.not_enough_coins'));
        }

        try {
            return DB::transaction(function () use ($user, $data, $name, $price): Family {
                $now = now();
                $family = Family::create([
                    'owner_id' => (int) $user->id,
                    'name' => $name,
                    'intro' => mb_substr(trim((string) ($data['intro'] ?? '')), 0, 500),
                    'notice' => mb_substr(trim((string) ($data['notice'] ?? '')), 0, 500),
                    'image' => $data['image'] ?? null,
                    'experience' => 0,
                    'level_id' => null,
                ]);
                try {
                    CoinDebit::charge($user, $price, UserCoinLogType::FAMILY, 'family_create:' . $family->id, $name);
                } catch (NotInfMoneyException) {
                    throw new FamilyException(__('family_center::feature.not_enough_coins'));
                }
                FamilyMember::create([
                    'family_id' => (int) $family->id,
                    'user_id' => (int) $user->id,
                    'role' => self::ROLE_OWNER,
                    'joined_at' => $now,
                ]);
                DB::table('users')->where('id', $user->id)->update(['family_id' => (int) $family->id]);
                $level = self::currentLevelFor(0);
                if ($level) {
                    $family->level_id = (int) $level->id;
                    $family->save();
                }
                $user->family_id = (int) $family->id;

                return $family->fresh(['owner', 'level', 'members']);
            });
        } catch (FamilyException $e) {
            throw $e;
        } catch (\Throwable $e) {
            throw new FamilyException(__('family_center::feature.create_failed'));
        }
    }

    public static function update(User $user, int $familyId, array $data): Family
    {
        $family = Family::query()->find($familyId);
        if (! $family) {
            throw new FamilyException(__('family_center::feature.not_found'));
        }
        if ((int) $family->owner_id !== (int) $user->id) {
            throw new FamilyException(__('family_center::feature.owner_only'));
        }
        $name = trim((string) ($data['name'] ?? $family->name));
        if ($name === '' || mb_strlen($name) > 100) {
            throw new FamilyException(__('family_center::feature.name_invalid'));
        }
        $family->name = $name;
        if (array_key_exists('intro', $data)) {
            $family->intro = mb_substr(trim((string) ($data['intro'] ?? '')), 0, 500);
        }
        if (array_key_exists('notice', $data)) {
            $family->notice = mb_substr(trim((string) ($data['notice'] ?? '')), 0, 500);
        }
        if (array_key_exists('image', $data)) {
            $family->image = $data['image'];
        }
        $family->save();

        return $family->fresh(['owner', 'level', 'members']);
    }

    public static function delete(User $user, int $familyId): void
    {
        $family = Family::query()->find($familyId);
        if (! $family) {
            throw new FamilyException(__('family_center::feature.not_found'));
        }
        if ((int) $family->owner_id !== (int) $user->id) {
            throw new FamilyException(__('family_center::feature.owner_only'));
        }
        DB::transaction(function () use ($family): void {
            $userIds = FamilyMember::query()->where('family_id', $family->id)->pluck('user_id')->all();
            FamilyReport::query()->where('family_id', $family->id)->delete();
            FamilyJoinRequest::query()->where('family_id', $family->id)->delete();
            FamilyMember::query()->where('family_id', $family->id)->delete();
            if ($userIds !== []) {
                DB::table('users')->whereIn('id', $userIds)->update(['family_id' => null]);
            }
            $family->delete();
        });
    }

    public static function join(User $user, int $familyId): FamilyJoinRequest
    {
        $family = Family::query()->find($familyId);
        if (! $family) {
            throw new FamilyException(__('family_center::feature.not_found'));
        }
        if (FamilyMember::query()->where('user_id', $user->id)->exists()) {
            throw new FamilyException(__('family_center::feature.already_in_family'));
        }
        $pending = FamilyJoinRequest::query()
            ->where('family_id', $family->id)
            ->where('user_id', $user->id)
            ->where('status', FamilyJoinRequest::STATUS_PENDING)
            ->first();
        if ($pending) {
            return $pending;
        }
        $request = FamilyJoinRequest::create([
            'family_id' => (int) $family->id,
            'user_id' => (int) $user->id,
            'status' => FamilyJoinRequest::STATUS_PENDING,
        ]);
        Notifier::sendSafely('families.join_request', (int) $family->owner_id, [
            'user' => (string) ($user->name ?? ''),
            'family' => (string) $family->name,
        ], ['fromUserId' => (int) $user->id]);

        return $request;
    }

    public static function accept(User $actor, int $requestId): FamilyMember
    {
        return DB::transaction(function () use ($actor, $requestId): FamilyMember {
            $request = FamilyJoinRequest::query()->lockForUpdate()->find($requestId);
            if (! $request || (int) $request->status !== FamilyJoinRequest::STATUS_PENDING) {
                throw new FamilyException(__('family_center::feature.request_not_found'));
            }
            $family = Family::query()->lockForUpdate()->find($request->family_id);
            if (! $family) {
                throw new FamilyException(__('family_center::feature.not_found'));
            }
            $actorMember = FamilyMember::query()->where('family_id', $family->id)->where('user_id', $actor->id)->first();
            if (! $actorMember || ! in_array((int) $actorMember->role, [self::ROLE_OWNER, self::ROLE_ADMIN], true)) {
                throw new FamilyException(__('family_center::feature.manager_only'));
            }
            if (FamilyMember::query()->where('user_id', $request->user_id)->exists()) {
                $request->status = FamilyJoinRequest::STATUS_REJECTED;
                $request->handled_by = (int) $actor->id;
                $request->handled_at = now();
                $request->save();
                throw new FamilyException(__('family_center::feature.user_already_in_family'));
            }
            $count = FamilyMember::query()->where('family_id', $family->id)->count();
            if ($count >= self::maxMembers($family)) {
                throw new FamilyException(__('family_center::feature.family_full'));
            }
            $member = FamilyMember::create([
                'family_id' => (int) $family->id,
                'user_id' => (int) $request->user_id,
                'role' => self::ROLE_MEMBER,
                'joined_at' => now(),
            ]);
            DB::table('users')->where('id', $request->user_id)->update(['family_id' => (int) $family->id]);
            $request->status = FamilyJoinRequest::STATUS_ACCEPTED;
            $request->handled_by = (int) $actor->id;
            $request->handled_at = now();
            $request->save();
            Notifier::sendSafely('families.join_accepted', (int) $request->user_id, ['family' => (string) $family->name]);

            return $member;
        });
    }

    public static function reject(User $actor, int $requestId): void
    {
        $request = FamilyJoinRequest::query()->find($requestId);
        if (! $request || (int) $request->status !== FamilyJoinRequest::STATUS_PENDING) {
            throw new FamilyException(__('family_center::feature.request_not_found'));
        }
        $family = Family::query()->find($request->family_id);
        if (! $family) {
            throw new FamilyException(__('family_center::feature.not_found'));
        }
        $actorMember = FamilyMember::query()->where('family_id', $family->id)->where('user_id', $actor->id)->first();
        if (! $actorMember || ! in_array((int) $actorMember->role, [self::ROLE_OWNER, self::ROLE_ADMIN], true)) {
            throw new FamilyException(__('family_center::feature.manager_only'));
        }
        $request->status = FamilyJoinRequest::STATUS_REJECTED;
        $request->handled_by = (int) $actor->id;
        $request->handled_at = now();
        $request->save();
        Notifier::sendSafely('families.join_rejected', (int) $request->user_id, ['family' => (string) $family->name]);
    }

    public static function leave(User $user, int $familyId): void
    {
        $member = FamilyMember::query()->where('family_id', $familyId)->where('user_id', $user->id)->first();
        if (! $member) {
            throw new FamilyException(__('family_center::feature.not_member'));
        }
        if ((int) $member->role === self::ROLE_OWNER) {
            throw new FamilyException(__('family_center::feature.owner_cannot_leave'));
        }
        DB::transaction(function () use ($member, $user): void {
            $member->delete();
            DB::table('users')->where('id', $user->id)->update(['family_id' => null]);
        });
    }

    public static function addMember(User $actor, int $familyId, string $uid): FamilyMember
    {
        $family = Family::query()->find($familyId);
        if (! $family) {
            throw new FamilyException(__('family_center::feature.not_found'));
        }
        $actorMember = FamilyMember::query()->where('family_id', $familyId)->where('user_id', $actor->id)->first();
        if (! $actorMember || ! in_array((int) $actorMember->role, [self::ROLE_OWNER, self::ROLE_ADMIN], true)) {
            throw new FamilyException(__('family_center::feature.manager_only'));
        }
        $uid = trim($uid);
        if ($uid === '') {
            throw new FamilyException(__('family_center::feature.uid_required'));
        }
        $target = User::query()->where('uid', $uid)->first();
        if (! $target) {
            throw new FamilyException(__('family_center::feature.user_not_found'));
        }
        if (FamilyMember::query()->where('user_id', $target->id)->exists()) {
            throw new FamilyException(__('family_center::feature.user_already_in_family'));
        }
        if (FamilyMember::query()->where('family_id', $familyId)->count() >= self::maxMembers($family)) {
            throw new FamilyException(__('family_center::feature.family_full'));
        }

        return DB::transaction(function () use ($family, $target): FamilyMember {
            $member = FamilyMember::create([
                'family_id' => (int) $family->id,
                'user_id' => (int) $target->id,
                'role' => self::ROLE_MEMBER,
                'joined_at' => now(),
            ]);
            DB::table('users')->where('id', $target->id)->update(['family_id' => (int) $family->id]);
            FamilyJoinRequest::query()
                ->where('family_id', $family->id)
                ->where('user_id', $target->id)
                ->where('status', FamilyJoinRequest::STATUS_PENDING)
                ->update([
                    'status' => FamilyJoinRequest::STATUS_ACCEPTED,
                    'handled_by' => (int) $family->owner_id,
                    'handled_at' => now(),
                ]);
            Notifier::sendSafely('families.join_accepted', (int) $target->id, ['family' => (string) $family->name]);

            return $member;
        });
    }

    public static function removeMember(User $actor, int $familyId, int $userId): void
    {
        $family = Family::query()->find($familyId);
        if (! $family) {
            throw new FamilyException(__('family_center::feature.not_found'));
        }
        $actorMember = FamilyMember::query()->where('family_id', $familyId)->where('user_id', $actor->id)->first();
        if (! $actorMember || ! in_array((int) $actorMember->role, [self::ROLE_OWNER, self::ROLE_ADMIN], true)) {
            throw new FamilyException(__('family_center::feature.manager_only'));
        }
        $target = FamilyMember::query()->where('family_id', $familyId)->where('user_id', $userId)->first();
        if (! $target) {
            throw new FamilyException(__('family_center::feature.not_member'));
        }
        if ((int) $target->role === self::ROLE_OWNER) {
            throw new FamilyException(__('family_center::feature.owner_cannot_remove'));
        }
        if ((int) $actorMember->role === self::ROLE_ADMIN && (int) $target->role !== self::ROLE_MEMBER) {
            throw new FamilyException(__('family_center::feature.admin_cannot_remove_admin'));
        }
        DB::transaction(function () use ($target, $family, $userId): void {
            $target->delete();
            DB::table('users')->where('id', $userId)->update(['family_id' => null]);
        });
        Notifier::sendSafely('families.member_removed', $userId, ['family' => (string) $family->name]);
    }

    public static function setRole(User $actor, int $familyId, int $userId, int $role): FamilyMember
    {
        if (! in_array($role, [self::ROLE_ADMIN, self::ROLE_MEMBER], true)) {
            throw new FamilyException(__('family_center::feature.invalid_role'));
        }
        $family = Family::query()->find($familyId);
        if (! $family) {
            throw new FamilyException(__('family_center::feature.not_found'));
        }
        if ((int) $family->owner_id !== (int) $actor->id) {
            throw new FamilyException(__('family_center::feature.owner_only'));
        }
        $target = FamilyMember::query()->where('family_id', $familyId)->where('user_id', $userId)->first();
        if (! $target) {
            throw new FamilyException(__('family_center::feature.not_member'));
        }
        if ((int) $target->role === self::ROLE_OWNER) {
            throw new FamilyException(__('family_center::feature.owner_role_fixed'));
        }
        if ($role === self::ROLE_ADMIN && (int) $target->role !== self::ROLE_ADMIN) {
            $admins = FamilyMember::query()->where('family_id', $familyId)->where('role', self::ROLE_ADMIN)->count();
            if ($admins >= self::maxAdmins($family)) {
                throw new FamilyException(__('family_center::feature.admin_limit'));
            }
        }
        $target->role = $role;
        $target->save();
        if ($role === self::ROLE_ADMIN) {
            Notifier::sendSafely('families.admin_promoted', $userId, ['family' => (string) $family->name]);
        }

        return $target;
    }

    public static function report(User $user, int $familyId, string $reason, ?string $details): FamilyReport
    {
        $family = Family::query()->find($familyId);
        if (! $family) {
            throw new FamilyException(__('family_center::feature.not_found'));
        }
        if (! in_array($reason, self::REPORT_REASONS, true)) {
            throw new FamilyException(__('family_center::feature.invalid_reason'));
        }
        if (FamilyMember::query()->where('family_id', $familyId)->where('user_id', $user->id)->exists()) {
            throw new FamilyException(__('family_center::feature.cannot_report_own'));
        }
        $key = 'family_report:' . $user->id;
        if (RateLimiter::tooManyAttempts($key, self::REPORT_LIMIT_PER_MINUTE)) {
            throw new FamilyException(__('family_center::feature.report_throttled'));
        }
        RateLimiter::hit($key, 60);

        return FamilyReport::updateOrCreate(
            ['family_id' => $familyId, 'user_id' => $user->id],
            ['reason' => $reason, 'details' => $details !== null ? mb_substr(trim($details), 0, 500) : null]
        );
    }

    /** @return list<array<string,mixed>> */
    public static function ranking(string $period, ?int $viewerId): array
    {
        $now = now();
        $start = match ($period) {
            'day' => $now->copy()->startOfDay(),
            'week' => $now->copy()->startOfWeek(CarbonInterface::SUNDAY)->startOfDay(),
            default => $now->copy()->startOfMonth()->startOfDay(),
        };
        $end = $now->copy()->endOfDay();

        $rows = [];
        if (Schema::hasTable('gift_logs') && Schema::hasColumn('gift_logs', 'receiver_family_id')) {
            $rows = DB::table('gift_logs')
                ->whereNotNull('receiver_family_id')
                ->where('receiver_family_id', '>', 0)
                ->whereBetween('created_at', [$start, $end])
                ->selectRaw('receiver_family_id as family_id, SUM(giftPrice) as score')
                ->groupBy('receiver_family_id')
                ->orderByDesc('score')
                ->limit(50)
                ->get()
                ->all();
        }

        $ids = array_map(fn ($r): int => (int) $r->family_id, $rows);
        $scores = [];
        if ($ids === []) {
            $families = Family::query()
                ->with(['owner', 'level'])
                ->withCount('members')
                ->orderByDesc('experience')
                ->orderBy('id')
                ->limit(50)
                ->get();
            foreach ($families as $family) {
                $scores[(int) $family->id] = (int) $family->experience;
            }
        } else {
            foreach ($rows as $row) {
                $scores[(int) $row->family_id] = (int) round((float) $row->score);
            }
            $families = Family::query()
                ->with(['owner', 'level'])
                ->withCount('members')
                ->whereIn('id', $ids)
                ->get()
                ->sortByDesc(fn (Family $f): int => (int) ($scores[(int) $f->id] ?? 0))
                ->values();
        }

        $out = [];
        $rank = 1;
        foreach ($families as $family) {
            $payload = self::familyPayload($family, $viewerId);
            $payload['rank'] = $rank++;
            $payload['score'] = $scores[(int) $family->id] ?? 0;
            $out[] = $payload;
        }

        return $out;
    }

    public static function addGiftExperience(array $receiverIds, int|float $amount): void
    {
        $amount = (int) round((float) $amount);
        if ($amount <= 0 || $receiverIds === []) {
            return;
        }
        $members = FamilyMember::query()->whereIn('user_id', array_map('intval', $receiverIds))->get();
        $perFamily = [];
        foreach ($members as $member) {
            $perFamily[(int) $member->family_id] = ($perFamily[(int) $member->family_id] ?? 0) + $amount;
        }
        foreach ($perFamily as $familyId => $add) {
            $family = Family::query()->find($familyId);
            if (! $family) {
                continue;
            }
            $oldLevelId = $family->level_id ? (int) $family->level_id : null;
            DB::table('families')->where('id', $familyId)->increment('experience', $add);
            $family->refresh();
            $level = self::currentLevelFor((int) $family->experience);
            if ($level) {
                $family->level_id = (int) $level->id;
                $family->save();
                if ($oldLevelId !== null && $oldLevelId !== (int) $level->id && (int) $level->experience_required > 0) {
                    $userIds = FamilyMember::query()->where('family_id', $familyId)->pluck('user_id')->all();
                    foreach ($userIds as $uid) {
                        Notifier::sendSafely('families.level_up', (int) $uid, [
                            'family' => (string) $family->name,
                            'level' => (string) $level->name,
                        ]);
                    }
                }
            }
        }
    }
}
