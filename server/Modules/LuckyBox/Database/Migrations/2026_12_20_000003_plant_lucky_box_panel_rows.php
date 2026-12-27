<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * Baris panel modul Lucky Box: bagian sidebar dengan tiga halamannya dan izin yang diminta halaman-halaman itu.
 * Idempotent: run kedua tidak menulis apa pun.
 */
return new class extends Migration
{
    /** @var array<string,array{0:string,1:string}> uri => [title, permission] */
    private array $pages = [
        'lucky-boxes' => ['Box types', 'browse-lucky-boxes'],
        'lucky-box-uses' => ['Boxes', 'browse-lucky-box-uses'],
        'lucky-box-settings' => ['Settings', 'browse-lucky-box-settings'],
    ];

    /** @var array<string,array{0:string,1:string,2:string}> slug => [name, method, path] */
    private array $permissions = [
        'browse-lucky-boxes' => ['Browse box types', 'GET', '/admin/lucky-boxes'],
        'create-lucky-boxes' => ['Create a box type', 'POST', '/admin/lucky-boxes'],
        'edit-lucky-boxes' => ['Edit a box type', 'PUT', '/admin/lucky-boxes/*'],
        'delete-lucky-boxes' => ['Delete a box type', 'DELETE', '/admin/lucky-boxes/*'],
        'show-lucky-boxes' => ['Show a box type', 'GET', '/admin/lucky-boxes/*'],
        'browse-lucky-box-uses' => ['Browse boxes', 'GET', '/admin/lucky-box-uses'],
        'show-lucky-box-uses' => ['Show a box', 'GET', '/admin/lucky-box-uses/*'],
        'browse-lucky-box-settings' => ['Browse Lucky Box settings', 'GET', '/admin/lucky-box-settings'],
        'edit-lucky-box-settings' => ['Save Lucky Box settings', 'POST', '/admin/lucky-box-settings'],
    ];

    public function up(): void
    {
        if (! Schema::hasTable('admin_menu') || ! Schema::hasTable('admin_permissions')) {
            return;
        }

        $now = now();

        $sectionId = DB::table('admin_menu')
            ->where('parent_id', 0)
            ->where('title', 'Lucky Box')
            ->value('id');

        if ($sectionId === null) {
            $sectionId = DB::table('admin_menu')->insertGetId([
                'parent_id' => 0,
                'order' => (int) DB::table('admin_menu')->where('parent_id', 0)->max('order') + 1,
                'title' => 'Lucky Box',
                'icon' => 'fa-gift',
                'uri' => null,
                'created_at' => $now,
                'updated_at' => $now,
            ]);
        }

        $order = 1;
        foreach ($this->pages as $uri => [$title, $permission]) {
            $exists = DB::table('admin_menu')->where('parent_id', $sectionId)->where('uri', $uri)->exists();
            if (! $exists) {
                DB::table('admin_menu')->insert([
                    'parent_id' => $sectionId,
                    'order' => $order,
                    'title' => $title,
                    'icon' => '•',
                    'uri' => $uri,
                    'permission' => $permission,
                    'created_at' => $now,
                    'updated_at' => $now,
                ]);
            }
            $order++;
        }

        foreach ($this->permissions as $slug => [$name, $method, $path]) {
            $permissionId = DB::table('admin_permissions')->where('slug', $slug)->value('id');
            if ($permissionId === null) {
                $permissionId = DB::table('admin_permissions')->insertGetId([
                    'name' => $name,
                    'slug' => $slug,
                    'http_method' => $method,
                    'http_path' => $path,
                    'created_at' => $now,
                    'updated_at' => $now,
                ]);
            }

            if (Schema::hasTable('admin_role_permissions') && Schema::hasTable('admin_roles')) {
                foreach (DB::table('admin_roles')->pluck('id') as $roleId) {
                    $granted = DB::table('admin_role_permissions')
                        ->where('role_id', $roleId)
                        ->where('permission_id', $permissionId)
                        ->exists();
                    if (! $granted) {
                        DB::table('admin_role_permissions')->insert([
                            'role_id' => $roleId,
                            'permission_id' => $permissionId,
                            'created_at' => $now,
                            'updated_at' => $now,
                        ]);
                    }
                }
            }
        }
    }

    public function down(): void
    {
        if (! Schema::hasTable('admin_menu')) {
            return;
        }

        $sectionId = DB::table('admin_menu')->where('parent_id', 0)->where('title', 'Lucky Box')->value('id');
        if ($sectionId !== null) {
            DB::table('admin_menu')->where('parent_id', $sectionId)->delete();
            DB::table('admin_menu')->where('id', $sectionId)->delete();
        }

        if (Schema::hasTable('admin_permissions')) {
            $ids = DB::table('admin_permissions')->whereIn('slug', array_keys($this->permissions))->pluck('id')->all();
            if (Schema::hasTable('admin_role_permissions') && $ids !== []) {
                DB::table('admin_role_permissions')->whereIn('permission_id', $ids)->delete();
            }
            DB::table('admin_permissions')->whereIn('slug', array_keys($this->permissions))->delete();
        }
    }
};
