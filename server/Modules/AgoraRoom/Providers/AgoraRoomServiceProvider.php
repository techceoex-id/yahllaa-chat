<?php

namespace Modules\AgoraRoom\Providers;

use Illuminate\Support\ServiceProvider;

class AgoraRoomServiceProvider extends ServiceProvider
{
    public function boot(): void
    {
        $routes = __DIR__ . '/../Routes/api.php';
        if (is_file($routes)) {
            $this->loadRoutesFrom($routes);
        }
    }
}
