<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * Menempelkan izin ke lima baris sidebar modul ini. Baris yang ditanam migrasi sebelumnya dibuat tanpa kolom
 * `permission`, dan pemeriksa integritas menu admin menolak membangun ulang menu kalau ada baris daun tanpa izin
 * ("5 leaf menu row(s) have no permission"), sehingga sinkronisasi panel ikut gagal. Idempoten.
 */
return new class extends Migration
{
    /** @var array<string,string> uri => slug izin halaman itu */
    private array $rows = [
        'special-ids' => 'browse-special-ids',
        'special-id-categories' => 'browse-special-id-categories',
        'special-id-plates' => 'browse-special-id-plates',
        'special-id-dedicate' => 'browse-special-id-dedicate',
        'special-id-history' => 'browse-special-id-history',
    ];

    public function up(): void
    {
        if (! Schema::hasTable('admin_menu') || ! Schema::hasTable('admin_permissions')) {
            return;
        }

        foreach ($this->rows as $uri => $slug) {
            $exists = DB::table('admin_permissions')->where('slug', $slug)->exists();
            if (! $exists) {
                continue;
            }

            DB::table('admin_menu')
                ->where('uri', $uri)
                ->whereNull('permission')
                ->update(['permission' => $slug, 'updated_at' => now()]);
        }
    }

    public function down(): void
    {
        if (! Schema::hasTable('admin_menu')) {
            return;
        }

        DB::table('admin_menu')->whereIn('uri', array_keys($this->rows))->update(['permission' => null, 'updated_at' => now()]);
    }
};
