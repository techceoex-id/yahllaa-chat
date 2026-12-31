<?php

declare(strict_types=1);

namespace Modules\EventWeeklyStar\Console;

use Illuminate\Console\Command;
use Modules\EventWeeklyStar\Entities\WeeklyStarEdition;
use Modules\EventWeeklyStar\Services\WeeklyStarService;

class WeeklyStarSettleCommand extends Command
{
    protected $signature = 'weekly-star:settle {--edition= : Settle one edition id} {--force : Settle even before end time}';

    protected $description = 'Settle ended Weekly Star editions and pay rank/target prizes';

    public function handle(WeeklyStarService $service): int
    {
        $query = WeeklyStarEdition::query()->where('status', 'active');
        if ($this->option('edition')) {
            $query->whereKey((int) $this->option('edition'));
        } else {
            $query->whereNull('settled_at')->where('end_at', '<=', now());
        }

        $editions = $query->get();
        if ($editions->isEmpty()) {
            $this->info('No Weekly Star editions to settle.');

            return self::SUCCESS;
        }

        foreach ($editions as $edition) {
            $result = $service->settle($edition, (bool) $this->option('force') || (bool) $this->option('edition'));
            $this->info(sprintf(
                'Weekly Star #%d settled: paid=%d pending=%d skipped=%d',
                $edition->id,
                $result['paid'],
                $result['pending'],
                $result['skipped']
            ));
        }

        return self::SUCCESS;
    }
}
