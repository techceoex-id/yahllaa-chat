<?php

declare(strict_types=1);

namespace Modules\FamilyCenter\Providers;

use App\Models\User;
use App\Support\UserPayload;
use Illuminate\Support\Facades\Event;
use Illuminate\Support\ServiceProvider;
use Modules\FamilyCenter\Entities\Family;
use Modules\FamilyCenter\Entities\FamilyMember;
use Modules\FamilyCenter\Listeners\FamilyGiftListener;
use Modules\FamilyCenter\Services\FamilyCenterService;
use Modules\Gifts\Events\GiftSent;

class FamilyCenterServiceProvider extends ServiceProvider
{
    public function register(): void
    {
        $this->app->singleton(FamilyCenterService::class);
    }

    public function boot(): void
    {
        $dir = dirname(__DIR__);
        $this->loadMigrationsFrom($dir . '/Database/Migrations');
        $this->loadTranslationsFrom($dir . '/Resources/lang', 'family_center');
        $this->loadViewsFrom($dir . '/Resources/views', 'family_center');

        if (class_exists(GiftSent::class)) {
            Event::listen(GiftSent::class, FamilyGiftListener::class);
        }

        User::resolveRelationUsing('family', fn (User $u) => $u->belongsTo(Family::class, 'family_id'));
        User::resolveRelationUsing('familyMembership', fn (User $u) => $u->hasOne(FamilyMember::class, 'user_id'));

        $familyData = static function (object $user): array {
            if ($user instanceof User) {
                $userId = (int) $user->id;
            } elseif (isset($user->user_id) && (int) $user->user_id > 0) {
                $userId = (int) $user->user_id;
            } elseif (isset($user->id)) {
                $userId = (int) $user->id;
            } else {
                return ['family_data' => null];
            }
            if ($userId <= 0) {
                return ['family_data' => null];
            }
            $membership = FamilyMember::query()->where('user_id', $userId)->first();
            if (! $membership) {
                return ['family_data' => null];
            }
            $family = Family::query()->with(['level'])->withCount('members')->find($membership->family_id);
            if (! $family) {
                return ['family_data' => null];
            }
            $level = $family->level ?: FamilyCenterService::currentLevelFor((int) $family->experience);

            return ['family_data' => [
                'id' => (int) $family->id,
                'name' => (string) $family->name,
                'image' => (string) ($family->image ?? ''),
                'image_url' => $family->image ? (string) getImagePath((string) $family->image) : '',
                'role' => FamilyCenterService::roleName((int) $membership->role),
                'member_count' => (int) ($family->members_count ?? 0),
                'level' => FamilyCenterService::levelPayload($level),
            ]];
        };

        foreach (['my_data', 'profile_card', 'show_user', 'user_v1', 'user_v2', 'mini_user', 'short_user', 'user_search_v1', 'search_user'] as $screen) {
            UserPayload::extend($screen, 'family_center', $familyData);
        }
    }
}
