<?php

namespace App\Console\Commands;

use App\Support\Uploads\UploadScopes;
use App\Support\Uploads\Uploads;
use Illuminate\Console\Command;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Cache;
use Modules\Levels\Entities\LevelTier;

/**
 * Memasang logo level dari satu folder: nama berkas membawa nomor level (LV.41.webp, 41.png, level_41.webp).
 * Level yang sudah ada hanya diganti gambarnya; level yang belum ada dibuat dengan exp lanjutan dari tangga
 * terakhir (rasio dua exp terakhir), jadi kurva yang sudah berjalan tidak berubah bentuknya.
 */
class ImportLevelImages extends Command
{
    protected $signature = 'levels:import-images {dir=/app/storage/level-import} {--type=2} {--from=0} {--to=0} {--skip-existing : level yang sudah punya gambar dilewati} {--exp-from=0 : ambil exp dari tangga lain untuk level yang dibuat}';

    protected $description = 'Pasang logo level dari folder (nama berkas = nomor level) ke tangga level';

    public function handle(): int
    {
        $dir = (string) $this->argument('dir');
        $type = (int) $this->option('type');
        $from = (int) $this->option('from');
        $skipExisting = (bool) $this->option('skip-existing');
        $expFrom = (int) $this->option('exp-from');
        $to = (int) $this->option('to');

        if (! is_dir($dir)) {
            $this->error("folder tidak ada: {$dir}");

            return self::FAILURE;
        }

        $files = [];
        foreach (glob($dir . '/*') ?: [] as $path) {
            if (! is_file($path)) {
                continue;
            }
            $ext = strtolower(pathinfo($path, PATHINFO_EXTENSION));
            if (! in_array($ext, ['webp', 'png', 'jpg', 'jpeg', 'gif'], true)) {
                continue;
            }
            $stem = pathinfo($path, PATHINFO_FILENAME);
            if (preg_match('/(\d{1,4})/', $stem, $m) !== 1) {
                continue;
            }
            $level = (int) $m[1];
            if (($from > 0 && $level < $from) || ($to > 0 && $level > $to)) {
                continue;
            }
            $files[$level] = $path;
        }

        if ($files === []) {
            $this->error('tidak ada berkas gambar bernomor di folder itu');

            return self::FAILURE;
        }
        ksort($files);

        $rows = LevelTier::query()->where('type', $type)->orderBy('level')->get();
        $byLevel = $rows->keyBy('level');
        $maxLevel = (int) ($rows->max('level') ?: 0);
        $lastExp = (int) ($rows->last()->exp ?? 0);
        $prevExp = (int) ($rows->slice(-2, 1)->first()->exp ?? 0);
        $ratio = ($lastExp > 0 && $prevExp > 0 && $lastExp > $prevExp) ? ($lastExp / $prevExp) : 1.33;
        $exp = $lastExp;

        // tangga yang masih kosong tidak punya kurva: exp-nya diambil dari tangga lain (--exp-from) supaya
        // tidak semua level lahir dengan exp 0 dan bentrok di kunci unik (type, exp).
        $borrowed = [];
        if ($expFrom > 0 && $expFrom !== $type) {
            foreach (LevelTier::query()->where('type', $expFrom)->get(['level', 'exp']) as $row) {
                $borrowed[(int) $row->level] = (int) $row->exp;
            }
        }

        $created = 0;
        $skipped = 0;
        $updated = 0;
        $failed = 0;

        foreach ($files as $level => $path) {
            try {
                $file = new UploadedFile($path, basename($path), null, null, true);
                $stored = Uploads::store($file, UploadScopes::get('levels_badges'))->path;

                $row = $byLevel->get($level);
                if ($row instanceof LevelTier && $skipExisting && trim((string) $row->img) !== '') {
                    $skipped++;
                    continue;
                }
                if ($row instanceof LevelTier) {
                    $row->img = $stored;
                    $row->save();
                    $updated++;
                    $this->line("lv{$level} diganti -> {$stored}");
                } else {
                    if (isset($borrowed[$level])) {
                        $exp = $borrowed[$level];
                    } elseif ($exp <= 0) {
                        $exp = isset($borrowed[1]) ? $borrowed[1] : 500;
                    } else {
                        $exp = (int) round($exp * $ratio);
                    }
                    while (LevelTier::query()->where(['type' => $type, 'exp' => $exp])->exists()) {
                        $exp = (int) round(($exp > 0 ? $exp : 1) * $ratio);
                    }
                    LevelTier::query()->create(['type' => $type, 'level' => $level, 'exp' => $exp, 'img' => $stored]);
                    $created++;
                    $this->line("lv{$level} dibuat exp={$exp} -> {$stored}");
                }
            } catch (\Throwable $e) {
                $failed++;
                $this->warn("lv{$level} gagal: " . $e->getMessage());
            }
        }

        Cache::forget('level_tiers');

        $this->info("selesai: {$created} dibuat, {$updated} diganti, {$skipped} dilewati, {$failed} gagal (tangga type {$type}, sebelumnya maks level {$maxLevel})");

        return self::SUCCESS;
    }
}
