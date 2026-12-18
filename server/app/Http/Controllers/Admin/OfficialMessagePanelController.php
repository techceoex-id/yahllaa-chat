<?php

namespace App\Http\Controllers\Admin;

use Encore\Admin\Layout\Content;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

/**
 * Pengumuman resmi di dalam layout panel (bar admin tetap ada).
 */
class OfficialMessagePanelController
{
    private const KIND = 'official.announcement';

    public function index(Content $content)
    {
        $rows = DB::table('official_messages as m')
            ->leftJoin('official_message_reads as r', 'r.official_message_id', '=', 'm.id')
            ->where('m.kind', self::KIND)
            ->groupBy('m.id', 'm.title', 'm.user_id', 'm.created_at')
            ->orderByDesc('m.id')
            ->limit(20)
            ->get(['m.id', 'm.title', 'm.user_id', 'm.created_at', DB::raw('COUNT(r.id) as pembaca')]);

        return $content->title('Pesan Resmi')->body(view('admin.pesan-resmi', ['rows' => $rows]));
    }

    public function send(Request $request)
    {
        $title = trim((string) $request->input('title', ''));
        $body = trim((string) $request->input('body', ''));
        $userId = (int) $request->input('user_id', 0);

        if ($title === '' || $body === '') {
            admin_toastr('Judul dan isi wajib diisi', 'error');

            return back();
        }

        DB::table('official_messages')->insert([
            'title' => mb_substr($title, 0, 250),
            'title_ar' => mb_substr($title, 0, 250),
            'user_id' => max(0, $userId),
            'type' => 1,
            'kind' => self::KIND,
            'data' => json_encode([
                'body' => $body,
                'content' => $body,
                'title' => $title,
                'sent_by' => 'panel',
            ], JSON_UNESCAPED_UNICODE),
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        admin_toastr('Pengumuman terkirim ke ' . ($userId > 0 ? ('user #' . $userId) : 'semua user'), 'success');

        return back();
    }
}
