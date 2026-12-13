<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\File;
use Illuminate\Support\Facades\Schema;

/**
 * Owner 2026-12-13: semua exp level user direset. Yang dinolkan adalah exp yang dipakai tangga level
 * (wealth: total_diamond_send + sub_sender_num; charm: total_diamond_received + sub_receiver_num) dan
 * level yang tersimpan (sender_level, received_level, sub_sender_level).
 *
 * Sebelum menulis, semua baris yang tidak nol disimpan ke storage/app/backups/reset-levels-<waktu>.csv,
 * dan down() memulihkan dari berkas terbaru itu. Riwayat user_level_logs tidak dihapus (jejak audit).
 */
return new class extends Migration
{
    private const COLUMNS = [
        'total_diamond_send',
        'sub_sender_num',
        'total_diamond_received',
        'sub_receiver_num',
        'sender_level',
        'received_level',
        'sub_sender_level',
    ];

    private const CACHES = ['level_tiers', 'level_tiers_data', 'levels_chunks', 'level_tiers_grouped_by_type', 'level_tiers_by_type'];

    public function up(): void
    {
        if (! Schema::hasTable('users')) {
            return;
        }
        $columns = array_values(array_filter(self::COLUMNS, fn ($c) => Schema::hasColumn('users', $c)));
        if ($columns === []) {
            return;
        }

        $dir = storage_path('app/backups');
        File::ensureDirectoryExists($dir);
        $file = $dir . '/reset-levels-' . now()->format('Ymd-His') . '.csv';
        $handle = fopen($file, 'w');
        if ($handle === false) {
            throw new RuntimeException('tidak bisa menulis cadangan exp user');
        }

        $where = function ($q) use ($columns) {
            foreach ($columns as $c) {
                $q->orWhere($c, '>', 0);
            }
        };

        fputcsv($handle, array_merge(['id'], $columns));
        $saved = 0;
        DB::table('users')->where($where)->select(array_merge(['id'], $columns))->orderBy('id')
            ->chunk(5000, function ($rows) use ($handle, $columns, &$saved) {
                foreach ($rows as $row) {
                    $line = [(int) $row->id];
                    foreach ($columns as $c) {
                        $line[] = (int) ($row->{$c} ?? 0);
                    }
                    fputcsv($handle, $line);
                    $saved++;
                }
            });
        fclose($handle);

        $zero = array_fill_keys($columns, 0);
        $touched = 0;
        DB::table('users')->where($where)->chunkById(1000, function ($rows) use ($zero, &$touched) {
            $ids = array_map(fn ($r) => (int) $r->id, $rows);
            $touched += DB::table('users')->whereIn('id', $ids)->update($zero);
        });

        Cache::forget('level_tiers');
        foreach (self::CACHES as $key) {
            Cache::forget($key);
        }

        echo "reset level: cadangan {$saved} baris -> {$file}, {$touched} user dinolkan\n";
    }

    public function down(): void
    {
        if (! Schema::hasTable('users')) {
            return;
        }
        $files = glob(storage_path('app/backups') . '/reset-levels-*.csv') ?: [];
        if ($files === []) {
            return;
        }
        sort($files);
        $file = end($files);
        $handle = fopen($file, 'r');
        if ($handle === false) {
            return;
        }
        $header = fgetcsv($handle);
        if ($header === false) {
            fclose($handle);

            return;
        }
        $columns = array_slice($header, 1);
        while (($line = fgetcsv($handle)) !== false) {
            if (count($line) !== count($header)) {
                continue;
            }
            $values = [];
            foreach ($columns as $i => $c) {
                $values[$c] = (int) $line[$i + 1];
            }
            DB::table('users')->where('id', (int) $line[0])->update($values);
        }
        fclose($handle);
        Cache::forget('level_tiers');
        echo "reset level dibatalkan dari {$file}\n";
    }
};
