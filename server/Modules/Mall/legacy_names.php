<?php

/**
 * The classes of the bag under their older names (models, queued payloads, the base's own code and the tests still
 * name them). Loaded by composer ("files") and aliased eagerly, not on demand: a `catch (WearException)` or an
 * `instanceof Pack` on an old name never reaches the autoloader.
 * The catalogue's classes (Ware, its repository, service, pickers, seeders and observer) are not here: nothing
 * outside the bag names them. The stored name `App\Models\Ware` is resolved by the morph map the bag's provider
 * registers.
 */
(static function (): void {
    $legacy = [
        'App\Models\Pack' => 'Modules\Mall\Models\Pack',
        'App\Models\Ware' => 'Modules\Mall\Models\Ware',
        'App\Services\Wear\WearService' => 'Modules\Mall\Services\Wear\WearService',
        'App\Services\Wear\WearSource' => 'Modules\Mall\Services\Wear\WearSource',
        'App\Services\Wear\WearException' => 'Modules\Mall\Services\Wear\WearException',
        'App\Services\Wear\PackEligibility' => 'Modules\Mall\Services\Wear\PackEligibility',
        'App\Helpers\UserPackHelper' => 'Modules\Mall\Support\UserPackHelper',
        'App\Console\Commands\WearReconcile' => 'Modules\Mall\Console\WearReconcile',
    ];

    foreach ($legacy as $old => $new) {
        if (! class_exists($old, false) && class_exists($new)) {
            class_alias($new, $old);
        }
    }

    $onDemand = [
        'App\Domain\Repositories\WareRepository' => 'Modules\Mall\Repositories\WareRepository',
        'App\Domain\Services\WareService' => 'Modules\Mall\Services\WareService',
        'App\Selectables\Wares' => 'Modules\Mall\Admin\Selectables\Wares',
        'App\Selectables\WaresByType' => 'Modules\Mall\Admin\Selectables\WaresByType',
        'App\Observers\WareObserver' => 'Modules\Mall\Observers\WareObserver',
    ];

    spl_autoload_register(static function (string $name) use ($onDemand): void {
        if (isset($onDemand[$name]) && ! class_exists($name, false) && class_exists($onDemand[$name])) {
            class_alias($onDemand[$name], $name);
        }
    }, true, false);
})();
