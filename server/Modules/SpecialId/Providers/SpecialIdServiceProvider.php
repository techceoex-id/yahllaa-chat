<?php

declare(strict_types=1);

namespace Modules\SpecialId\Providers;

use App\Support\UserIdFields;
use Illuminate\Support\ServiceProvider;
use Modules\SpecialId\Services\SpecialIds;

class SpecialIdServiceProvider extends ServiceProvider
{
    public function boot(): void
    {
        $this->loadMigrationsFrom(__DIR__ . '/../Database/Migrations');
        $this->loadTranslationsFrom(__DIR__ . '/../Resources/lang', 'id_khusus');

        // Fitur lain (VIP, hadiah, event) bisa memberi ID khusus lewat panggilan ini.
        \App\Support\FeatureCalls::register(
            'specialid.give',
            'specialid',
            fn (int $userId, int $wareId, ?int $days = null, string $source = 'feature'): bool => SpecialIds::give($userId, $wareId, $days, $source)
        );
        \App\Support\FeatureCalls::register(
            'specialid.held',
            'specialid',
            fn (array $userIds): array => SpecialIds::held($userIds)
        );

        // Nomor tampil user adalah ID khusus yang sedang dipakai (kalau ada), bukan uid akun biasa.
        // Ini membuat kartu user dan sheet profil room menampilkan ID khusus tanpa menunggu app membaca blok special_id.
        UserIdFields::contribute('specialid', function (?\App\Models\User $user): array {
            if ($user === null) {
                return [];
            }
            $worn = SpecialIds::wornFor((int) $user->id);
            $value = is_array($worn) ? trim((string) ($worn['value'] ?? '')) : '';

            return $value !== '' ? ['uid' => $value] : [];
        });

        // Kartu user membawa ID khusus yang sedang dipakai (kalau ada), supaya app bisa menggambar piringannya.
        foreach (['user_v1', 'user_v2', 'my_data', 'show_user', 'short_user', 'data_user', 'mini_user', 'profile_rooms', 'search_user', 'user_search_page', 'user_search_v1'] as $payload) {
            \App\Support\UserPayload::extend($payload, 'specialid', fn (\App\Models\User $user): array => [
                'special_id' => SpecialIds::wornFor((int) $user->id),
            ]);
        }
    }

    public function register(): void
    {
        $this->app->singleton(SpecialIds::class);

        // Nomor tampil dan nomor yang dicari: ID khusus yang sedang dipakai, kalau tidak uid.
        $this->app->bind(\App\Contracts\DisplayId::class, \Modules\SpecialId\Services\SpecialIdDisplayId::class);
    }
}
