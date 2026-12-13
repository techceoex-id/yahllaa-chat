<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\File;
use Illuminate\Support\Facades\Schema;

/**
 * Owner 2026-12-13: setelah exp direset, semua user dinaikkan ke level 1 (bukan 0). Exp tiap tangga diset
 * tepat ke ambang level 1 dari level_tiers, jadi pembaca level menghitung 1, dan sub level dikosongkan.
 * Cadangan baris yang berubah disimpan dulu ke storage/app/backups/level-one-<waktu>.csv; down() memulihkannya.
 */
return new class extends Migration
{
    private const LADDERS = [
        2 => ['exp' => 'total_diamond_send', 'sub' => 'sub_sender_num', 'level' => 'sender_level', 'sub_level' => 'sub_sender_level'],
        1 => ['exp' => 'total_diamond_received', 'sub' => 'sub_receiver_num', 'level' => 'received_level', 'sub_level' => 'sub_receiver_level'],
    ];

    private const CACHES = ['level_tiers', 'level_tiers_data', 'levels_chunks', 'level_tiers_grouped_by_type', 'level_tiers_by_type'];

    public function up(): void
    {
        if (! Schema::hasTable('users') || ! Schema::hasTable('level_tiers')) {
            return;
        }

        $set = [];
        foreach (self::LADDERS as $type => $cols) {
            $step = DB::table('level_tiers')->where('type', $type)->where('level', 1)->value('exp');
            if ($step === null) {
                continue;
            }
            if (Schema::hasColumn('users', $cols['exp'])) {
                $set[$cols['exp']] = (int) $step;
            }
            if (Schema::hasColumn('users', $cols['sub'])) {
                $set[$cols['sub']] = 0;
            }
            if (Schema::hasColumn('users', $cols['level'])) {
                $set[$cols['level']] = 1;
            }
            if (Schema::hasColumn('users', $cols['sub_level'])) {
                $set[$cols['sub_level']] = 0;
            }
        }
        if ($set === []) {
            return;
        }

        $dir = storage_path('app/backups');
        File::ensureDirectoryExists($dir);
        $file = $dir . '/level-one-' . now()->format('Ymd-His') . '.csv';
        $handle = fopen($file, 'w');
        if ($handle === false) {
            throw new RuntimeException('tidak bisa menulis cadangan level 1');
        }

        $columns = array_keys($set);
        fputcsv($handle, array_merge(['id'], $columns));
        $saved = 0;
        DB::table('users')->select(array_merge(['id'], $columns))->orderBy('id')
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

        $touched = DB::table('users')->update($set);

        Cache::forget('level_tiers');
        foreach (self::CACHES as $key) {
            Cache::forget($key);
        }

        echo 'level 1: ' . json_encode($set) . ", cadangan {$saved} baris -> {$file}, {$touched} user diset\n";
    }

    public function down(): void
    {
        if (! Schema::hasTable('users')) {
            return;
        }
        $files = glob(storage_path('app/backups') . '/level-one-*.csv') ?: [];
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
        echo "level 1 dibatalkan dari {$file}\n";
    }
};
