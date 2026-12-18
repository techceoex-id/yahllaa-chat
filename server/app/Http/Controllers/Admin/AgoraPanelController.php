<?php

namespace App\Http\Controllers\Admin;

use Encore\Admin\Layout\Content;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

/**
 * Setelan Agora: App ID dan App Certificate disimpan di tabel agora_settings.
 * Jalur non-modul supaya registry fitur bertanda tangan tidak tersentuh.
 */
class AgoraPanelController
{
    private function ensureTable(): void
    {
        DB::statement('CREATE TABLE IF NOT EXISTS agora_settings (
            id TINYINT UNSIGNED NOT NULL PRIMARY KEY,
            app_id VARCHAR(128) NULL,
            certificate TEXT NULL,
            enabled TINYINT(1) NOT NULL DEFAULT 0,
            updated_at TIMESTAMP NULL
        )');
    }

    public function index(Content $content)
    {
        $this->ensureTable();
        $row = DB::table('agora_settings')->where('id', 1)->first();

        return $content->title('Agora')->body(view('admin.agora', ['row' => $row]));
    }

    public function save(Request $request)
    {
        $this->ensureTable();

        $appId = trim((string) $request->input('app_id', ''));
        $cert = trim((string) $request->input('certificate', ''));
        $enabled = $request->boolean('enabled') ? 1 : 0;

        if ($appId === '') {
            admin_toastr('App ID wajib diisi', 'error');

            return back();
        }

        $data = ['app_id' => $appId, 'certificate' => $cert, 'enabled' => $enabled, 'updated_at' => now()];

        if (DB::table('agora_settings')->where('id', 1)->exists()) {
            DB::table('agora_settings')->where('id', 1)->update($data);
        } else {
            DB::table('agora_settings')->insert($data + ['id' => 1]);
        }

        admin_toastr('Setelan Agora disimpan', 'success');

        return back();
    }
}
