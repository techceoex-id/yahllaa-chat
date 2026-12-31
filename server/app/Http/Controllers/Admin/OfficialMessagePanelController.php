<?php

namespace App\Http\Controllers\Admin;

use Encore\Admin\Layout\Content;
use Illuminate\Http\Request;
use App\Models\User;
use App\Services\Notifications\PushProviders;
use App\Services\UserCounterServices;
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
        $image = trim((string) $request->input('image', ''));
        $url = trim((string) $request->input('url', ''));
        $buttonLabel = trim((string) $request->input('button_label', ''));

        if ($title === '' || $body === '') {
            admin_toastr('Judul dan isi wajib diisi', 'error');

            return back();
        }

        if ($image === '') {
            $image = 'https://api.yahllaachat.my.id/unduh/logo.png';
        }
        if ($url !== '' && $buttonLabel === '') {
            $buttonLabel = 'Update';
        }

        $messageId = DB::table('official_messages')->insertGetId([
            'title' => mb_substr($title, 0, 250),
            'title_ar' => mb_substr($title, 0, 250),
            'content' => $body,
            'img' => $image,
            'url' => $url,
            'user_id' => max(0, $userId),
            'type' => 1,
            'kind' => self::KIND,
            'data' => json_encode([
                'body' => $body,
                'content' => $body,
                'title' => $title,
                'img' => $image,
                'url' => $url,
                'button_label' => $buttonLabel,
                'action' => $url !== '' ? 'update' : '',
                'sent_by' => 'panel',
            ], JSON_UNESCAPED_UNICODE),
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        $tokens = User::query()
            ->when($userId > 0, fn ($q) => $q->where('id', $userId))
            ->where('is_logout', 0)
            ->whereNotNull('notification_id')
            ->where('notification_id', '!=', '')
            ->pluck('notification_id')
            ->filter()
            ->unique()
            ->values()
            ->all();

        if ($tokens !== []) {
            $pushData = [
                'official_message_id' => (string) $messageId,
                'inbox_type' => '1',
                'notification_type' => 'official_announcement',
                'kind' => self::KIND,
                'image' => $image,
                'url' => $url,
                'button_label' => $buttonLabel,
                'action' => $url !== '' ? 'update' : '',
            ];
            (new PushProviders())->send($tokens, $title, $body, $pushData, [
                'messageType' => 'official_announcement',
                'notification_type' => 'official_announcement',
            ]);
        }

        if ($userId > 0) {
            (new UserCounterServices())->eventUser(User::query()->find($userId), 'official-messages', 1);
        }

        admin_toastr('Pengumuman terkirim ke ' . ($userId > 0 ? ('user #' . $userId) : 'semua user'), 'success');

        return back();
    }
}
