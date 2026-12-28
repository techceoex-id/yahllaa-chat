<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /** @var array<string,array{0:string,1:string}> uri => [title, permission] */
    private array $pages = [
        'families' => ['Families', 'browse-families'],
        'family-levels' => ['Family Levels', 'browse-family-levels'],
        'family-users' => ['Family Users', 'browse-family-users'],
        'family-reports' => ['Family Reports', 'browse-family-reports'],
        'family-settings' => ['Family Settings', 'browse-family-settings'],
    ];

    /** @var array<string,array{0:string,1:string,2:string}> slug => [name, method, path] */
    private array $permissions = [
        'browse-families' => ['Browse families', 'GET', '/admin/families'],
        'create-families' => ['Create a family', 'POST', '/admin/families'],
        'edit-families' => ['Edit a family', 'PUT', '/admin/families/*'],
        'delete-families' => ['Delete a family', 'DELETE', '/admin/families/*'],
        'show-families' => ['Show a family', 'GET', '/admin/families/*'],
        'browse-family-levels' => ['Browse family levels', 'GET', '/admin/family-levels'],
        'create-family-levels' => ['Create a family level', 'POST', '/admin/family-levels'],
        'edit-family-levels' => ['Edit a family level', 'PUT', '/admin/family-levels/*'],
        'delete-family-levels' => ['Delete a family level', 'DELETE', '/admin/family-levels/*'],
        'show-family-levels' => ['Show a family level', 'GET', '/admin/family-levels/*'],
        'browse-family-users' => ['Browse family members', 'GET', '/admin/family-users'],
        'show-family-users' => ['Show a family member', 'GET', '/admin/family-users/*'],
        'browse-family-reports' => ['Browse family reports', 'GET', '/admin/family-reports'],
        'show-family-reports' => ['Show a family report', 'GET', '/admin/family-reports/*'],
        'browse-family-settings' => ['Browse Families settings', 'GET', '/admin/family-settings'],
        'edit-family-settings' => ['Save Families settings', 'POST', '/admin/family-settings'],
        'kick-family-member' => ['Remove a member from a family', 'POST', '/admin/families/*/members/*/remove'],
        'toggle-family-admin' => ['Change a family member role', 'POST', '/admin/families/*/members/*/role'],
    ];

    public function up(): void
    {
        if (! Schema::hasTable('settings')) {
            return;
        }

        if (! DB::table('settings')->where('key', 'family_price')->exists()) {
            DB::table('settings')->insert([
                'key' => 'family_price',
                'value' => '10000',
                'created_at' => now(),
                'updated_at' => now(),
            ]);
        }

        if (! Schema::hasTable('admin_menu') || ! Schema::hasTable('admin_permissions')) {
            return;
        }

        $now = now();
        $sectionId = DB::table('admin_menu')
            ->where('parent_id', 0)
            ->where('title', 'Families')
            ->value('id');

        if ($sectionId === null) {
            $sectionId = DB::table('admin_menu')->insertGetId([
                'parent_id' => 0,
                'order' => (int) DB::table('admin_menu')->where('parent_id', 0)->max('order') + 1,
                'title' => 'Families',
                'icon' => 'fa-users',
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
        if (Schema::hasTable('admin_menu')) {
            $sectionId = DB::table('admin_menu')->where('parent_id', 0)->where('title', 'Families')->value('id');
            if ($sectionId !== null) {
                DB::table('admin_menu')->where('parent_id', $sectionId)->delete();
                DB::table('admin_menu')->where('id', $sectionId)->delete();
            }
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
