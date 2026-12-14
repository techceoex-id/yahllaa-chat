<?php

namespace App\Console\Commands;

use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/** Diagnostik read-only: status baris gateway pembayaran dan paket koinnya. */
class GatewayDiag extends Command
{
    protected $signature = 'gateway:diag';

    protected $description = 'Tampilkan baris gateway, paket koin terbuka, dan jejak penutupan (read-only)';

    public function handle(): int
    {
        foreach (['payment_coins', 'coins'] as $table) {
            if (! Schema::hasTable($table)) {
                $this->line("tabel {$table}: TIDAK ADA");
                continue;
            }
            $this->line("tabel {$table}: " . implode(',', array_column(DB::select("SHOW COLUMNS FROM {$table}"), 'Field')));
        }

        if (Schema::hasTable('payment_coins')) {
            foreach (DB::table('payment_coins')->orderBy('id')->get() as $r) {
                $open = Schema::hasTable('coins') ? DB::table('coins')->where('payment_gateway_id', $r->id)
                    ->where(fn ($q) => $q->whereNull('status')->orWhere('status', '<>', 0))->count() : -1;
                $all = Schema::hasTable('coins') ? DB::table('coins')->where('payment_gateway_id', $r->id)->count() : -1;
                $this->line(sprintf('gateway id=%d title=%s type=%s status=%s updated=%s paket_terbuka=%d dari=%d',
                    $r->id, $r->title ?? '', $r->package_type ?? '', var_export($r->status ?? null, true), $r->updated_at ?? '-', $open, $all));
            }
        }

        $log = storage_path('logs/laravel-' . date('Y-m-d') . '.log');
        $this->line('log hari ini: ' . (is_file($log) ? 'ada' : 'tidak ada'));
        if (is_file($log)) {
            $out = [];
            exec('grep -iE "gateway_closed|closeIfEmpty|payment_coins" ' . escapeshellarg($log) . ' | tail -8', $out);
            foreach ($out as $line) {
                $this->line(substr($line, 0, 260));
            }
        }

        return self::SUCCESS;
    }
}
