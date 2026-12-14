<?php

use Illuminate\Http\Request;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Route;

/*
 * WhatsApp Cloud API (Meta). Dipakai untuk konfirmasi order dan notifikasi dari
 * server. Kredensial diambil dari .env supaya token bisa diganti tanpa deploy:
 * WHATSAPP_PHONE_NUMBER_ID, WHATSAPP_TOKEN, WHATSAPP_VERIFY_TOKEN, WHATSAPP_SEND_KEY.
 */

Route::get('webhook/whatsapp', function (Request $r) {
    $verify = (string) env('WHATSAPP_VERIFY_TOKEN', '');
    $mode = $r->query('hub_mode') ?? $r->query('hub.mode');
    $token = $r->query('hub_verify_token') ?? $r->query('hub.verify_token');
    $challenge = $r->query('hub_challenge') ?? $r->query('hub.challenge');

    if ($verify !== '' && $mode === 'subscribe' && hash_equals($verify, (string) $token)) {
        return response((string) $challenge, 200);
    }

    return response('forbidden', 403);
});

Route::post('webhook/whatsapp', function (Request $r) {
    Log::info('wa_webhook', ['payload' => $r->all()]);

    return response('ok', 200);
});

Route::post('whatsapp/send', function (Request $r) {
    $key = (string) env('WHATSAPP_SEND_KEY', '');
    if ($key !== '' && !hash_equals($key, (string) $r->header('X-WA-Key'))) {
        return response()->json(['ok' => false, 'error' => 'kunci salah'], 403);
    }

    $data = $r->validate([
        'to' => 'required|string|max:20',
        'text' => 'nullable|string|max:4000',
        'template' => 'nullable|string|max:120',
        'lang' => 'nullable|string|max:10',
        'params' => 'nullable|array',
    ]);

    $phoneId = (string) env('WHATSAPP_PHONE_NUMBER_ID', '');
    $token = (string) env('WHATSAPP_TOKEN', '');
    if ($phoneId === '' || $token === '') {
        return response()->json(['ok' => false, 'error' => 'whatsapp belum dikonfigurasi'], 503);
    }

    $to = preg_replace('/\D/', '', $data['to']);
    $payload = [
        'messaging_product' => 'whatsapp',
        'recipient_type' => 'individual',
        'to' => $to,
    ];

    if (!empty($data['template'])) {
        $payload['type'] = 'template';
        $payload['template'] = [
            'name' => $data['template'],
            'language' => ['code' => $data['lang'] ?? 'en_US'],
        ];
        $params = array_values(array_filter((array) ($data['params'] ?? []), fn ($v) => $v !== null && $v !== ''));
        if ($params) {
            $payload['template']['components'] = [[
                'type' => 'body',
                'parameters' => array_map(fn ($v) => ['type' => 'text', 'text' => (string) $v], $params),
            ]];
        }
    } else {
        if (empty($data['text'])) {
            return response()->json(['ok' => false, 'error' => 'isi text atau template'], 422);
        }
        $payload['type'] = 'text';
        $payload['text'] = ['preview_url' => false, 'body' => $data['text']];
    }

    $res = Http::withToken($token)->timeout(20)
        ->post("https://graph.facebook.com/v21.0/{$phoneId}/messages", $payload);

    return response()->json([
        'ok' => $res->successful(),
        'status' => $res->status(),
        'body' => $res->json(),
    ], $res->successful() ? 200 : 422);
})->middleware('throttle:30,1');
