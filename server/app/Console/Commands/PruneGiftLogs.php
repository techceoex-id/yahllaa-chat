<?php

namespace App\Console\Commands;

use Carbon\Carbon;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Schema;

/**
 * Keeps gift_logs bounded: every gift send inserts a row, and the table grew to
 * millions of rows (several GB). Old rows are deleted in bounded PK-ordered
 * batches so the table never fills the VPS disk without long locks.
 */
class PruneGiftLogs extends Command
{
    protected $signature = 'gift-logs:prune
                            {--days=30 : Keep gift_logs rows newer than this many days}
                            {--chunk=5000 : Rows per delete batch}';

    protected $description = 'Prune old gift_logs rows past the retention window';

    public function handle(): int
    {
        if (!Schema::hasTable('gift_logs')) {
            $this->warn('gift_logs table not found');

            return self::SUCCESS;
        }

        $days = max(1, (int) $this->option('days'));
        $chunk = max(1, (int) $this->option('chunk'));
        $cutoff = Carbon::now()->subDays($days);
        $total = 0;

        do {
            $deleted = DB::table('gift_logs')
                ->where('created_at', '<', $cutoff)
                ->orderBy('id')
                ->limit($chunk)
                ->delete();

            $total += $deleted;

            if ($deleted > 0) {
                $this->info("  gift_logs: deleted batch of {$deleted} (total {$total})");
                usleep(200000);
            }
        } while ($deleted > 0);

        Log::info('gift-logs:prune completed', [
            'days' => $days,
            'deleted' => $total,
            'cutoff' => $cutoff->toDateTimeString(),
        ]);

        $this->info("Done: deleted {$total} gift_logs rows older than {$days} days");

        return self::SUCCESS;
    }
}
