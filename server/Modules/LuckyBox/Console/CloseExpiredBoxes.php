<?php

declare(strict_types=1);

namespace Modules\LuckyBox\Console;

use Illuminate\Console\Command;
use Modules\LuckyBox\Services\LuckyBoxService;

class CloseExpiredBoxes extends Command
{
    protected $signature = 'luckybox:close-expired';

    protected $description = 'Tutup kotak Lucky Box yang waktunya habis: refund kotak Normal, undi pemenang kotak Super.';

    public function handle(): int
    {
        $closed = LuckyBoxService::closeExpired();
        $this->info('Closed: ' . $closed);

        return self::SUCCESS;
    }
}
