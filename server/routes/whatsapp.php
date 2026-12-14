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
        'text' => 'required|string|max:4000',
    ]);

    $phoneId = (string) env('WHATSAPP_PHONE_NUMBER_ID', '');
    $token = (string) env('WHATSAPP_TOKEN', '');
    if ($phoneId === '' || $token === '') {
        return response()->json(['ok' => false, 'error' => 'whatsapp belum dikonfigurasi'], 503);
    }

    $to = preg_replace('/\D/', '', $data['to']);
    $res = Http::withToken($token)->timeout(20)
        ->post("https://graph.facebook.com/v21.0/{$phoneId}/messages", [
            'messaging_product' => 'whatsapp',
            'recipient_type' => 'individual',
            'to' => $to,
            'type' => 'text',
            'text' => ['preview_url' => false, 'body' => $data['text']],
        ]);

    return response()->json([
        'ok' => $res->successful(),
        'status' => $res->status(),
        'body' => $res->json(),
    ], $res->successful() ? 200 : 422);
})->middleware('throttle:30,1');
