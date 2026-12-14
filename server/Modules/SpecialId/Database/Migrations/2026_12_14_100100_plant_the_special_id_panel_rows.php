<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * Baris panel modul ini: satu bagian sidebar "ID Khusus" dengan lima halaman, izin tiap halaman, dan baris piringan
 * level 1 sampai 8 supaya tinggal diisi berkasnya. Idempoten: jalan kedua tidak menulis apa pun.
 */
return new class extends Migration
{
    /** @var array<string,array{0:string,1:string}> uri => [judul, izin] */
    private array $pages = [
        'special-ids' => ['Daftar ID', 'browse-special-ids'],
        'special-id-categories' => ['Kategori', 'browse-special-id-categories'],
        'special-id-plates' => ['Piringan per Level', 'browse-special-id-plates'],
        'special-id-dedicate' => ['Beri ID', 'browse-special-id-dedicate'],
        'special-id-history' => ['Riwayat', 'browse-special-id-history'],
    ];

    /** @var array<string,array{0:string,1:string,2:string}> slug => [nama, method, path] */
    private array $permissions = [
        'browse-special-ids' => ['Lihat daftar ID', 'GET', '/admin/special-ids'],
        'create-special-ids' => ['Tambah ID', 'POST', '/admin/special-ids'],
        'edit-special-ids' => ['Ubah ID', 'PUT', '/admin/special-ids/*'],
        'delete-special-ids' => ['Hapus ID', 'DELETE', '/admin/special-ids/*'],
        'browse-special-id-categories' => ['Lihat kategori ID', 'GET', '/admin/special-id-categories'],
        'create-special-id-categories' => ['Tambah kategori ID', 'POST', '/admin/special-id-categories'],
        'edit-special-id-categories' => ['Ubah kategori ID', 'PUT', '/admin/special-id-categories/*'],
        'delete-special-id-categories' => ['Hapus kategori ID', 'DELETE', '/admin/special-id-categories/*'],
        'browse-special-id-plates' => ['Lihat piringan ID', 'GET', '/admin/special-id-plates'],
        'create-special-id-plates' => ['Tambah piringan ID', 'POST', '/admin/special-id-plates'],
        'edit-special-id-plates' => ['Ubah piringan ID', 'PUT', '/admin/special-id-plates/*'],
        'delete-special-id-plates' => ['Hapus piringan ID', 'DELETE', '/admin/special-id-plates/*'],
        'browse-special-id-dedicate' => ['Beri ID ke user', 'GET', '/admin/special-id-dedicate'],
        'create-special-id-dedicate' => ['Kirim ID ke user', 'POST', '/admin/special-id-dedicate'],
        'browse-special-id-history' => ['Lihat riwayat ID', 'GET', '/admin/special-id-history'],
    ];

    public function up(): void
    {
        if (! Schema::hasTable('admin_menu') || ! Schema::hasTable('admin_permissions')) {
            return;
        }

        $now = now();

        $sectionId = DB::table('admin_menu')->where('parent_id', 0)->where('title', 'ID Khusus')->value('id');
        if ($sectionId === null) {
            $sectionId = DB::table('admin_menu')->insertGetId([
                'parent_id' => 0,
                'order' => (int) DB::table('admin_menu')->where('parent_id', 0)->max('order') + 1,
                'title' => 'ID Khusus',
                'icon' => 'fa-id-badge',
                'uri' => null,
                'created_at' => $now,
                'updated_at' => $now,
            ]);
        }

        $order = 1;
        foreach ($this->pages as $uri => [$title, $permission]) {
            if (! DB::table('admin_menu')->where('parent_id', $sectionId)->where('uri', $uri)->exists()) {
                DB::table('admin_menu')->insert([
                    'parent_id' => $sectionId,
                    'order' => $order,
                    'title' => $title,
                    'icon' => '',
                    'uri' => $uri,
                    'created_at' => $now,
                    'updated_at' => $now,
                ]);
            }
            $order++;
        }

        foreach ($this->permissions as $slug => [$name, $method, $path]) {
            if (DB::table('admin_permissions')->where('slug', $slug)->exists()) {
                continue;
            }
            DB::table('admin_permissions')->insert([
                'name' => $name,
                'slug' => $slug,
                'http_method' => $method,
                'http_path' => $path,
                'created_at' => $now,
                'updated_at' => $now,
            ]);
        }

        if (Schema::hasTable('special_id_plates')) {
            for ($level = 1; $level <= 8; $level++) {
                if (! DB::table('special_id_plates')->where('level', $level)->exists()) {
                    DB::table('special_id_plates')->insert([
                        'level' => $level,
                        'image' => null,
                        'image_type' => 'svga',
                        'created_at' => $now,
                        'updated_at' => $now,
                    ]);
                }
            }
        }
    }

    public function down(): void
    {
        // baris panel dibiarkan supaya riwayat dan menu tidak hilang
    }
};
