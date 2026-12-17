<?php

namespace App\Http\Controllers\Api;

use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Http;

/**
 * Membaca halaman katalog UTD untuk AI Yahllaa.
 * Hanya host utdsoftware.com yang diizinkan, tanpa mengikuti redirect,
 * supaya endpoint ini tidak bisa dipakai membuka alamat lain.
 */
class UtdPageController
{
    private const ALLOWED_HOSTS = ['utdsoftware.com', 'www.utdsoftware.com'];

    public function read(Request $request): JsonResponse
    {
        $url = trim((string) $request->query('url', ''));
        $host = strtolower((string) parse_url($url, PHP_URL_HOST));
        $scheme = strtolower((string) parse_url($url, PHP_URL_SCHEME));

        if ($scheme !== 'https' || ! in_array($host, self::ALLOWED_HOSTS, true)) {
            return response()->json([
                'code' => 0,
                'message' => 'Hanya halaman https://utdsoftware.com yang bisa dibaca',
                'data' => null,
            ], 422);
        }

        try {
            $response = Http::withHeaders([
                'User-Agent' => 'Mozilla/5.0 (compatible; YahllaaReader/1.0)',
                'Accept-Language' => 'id,en;q=0.8,ar;q=0.6',
            ])->withoutRedirecting()->timeout(10)->get($url);
        } catch (\Throwable $e) {
            return response()->json(['code' => 0, 'message' => 'Halaman tidak bisa diambil', 'data' => null], 502);
        }

        if (! $response->successful()) {
            return response()->json([
                'code' => 0,
                'message' => 'Halaman membalas status '.$response->status(),
                'data' => null,
            ], 502);
        }

        $html = (string) $response->body();

        $title = '';
        if (preg_match('#<title[^>]*>(.*?)</title>#is', $html, $m)) {
            $title = trim(html_entity_decode(strip_tags($m[1]), ENT_QUOTES | ENT_HTML5, 'UTF-8'));
        }

        $text = preg_replace('#<(script|style|noscript|svg)[^>]*>.*?</\1>#is', ' ', $html);
        $text = preg_replace('#<[^>]+>#', ' ', (string) $text);
        $text = html_entity_decode((string) $text, ENT_QUOTES | ENT_HTML5, 'UTF-8');
        $text = preg_replace('/\s+/u', ' ', (string) $text);
        $text = trim((string) $text);
        $text = function_exists('mb_substr') ? mb_substr($text, 0, 8000, 'UTF-8') : substr($text, 0, 8000);

        return response()->json([
            'code' => 1,
            'data' => [
                'url' => $url,
                'title' => $title,
                'text' => $text,
            ],
        ]);
    }
}
