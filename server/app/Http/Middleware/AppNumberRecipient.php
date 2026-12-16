<?php

declare(strict_types=1);

namespace App\Http\Middleware;

use App\Models\User;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * The app shows a person by the long number it knows (the `uid`, or the special ID worn in its place) and sends that number when it
 * gifts a VIP; the VIP module works with the account id. This rewrites `user_id` to the account id before the module reads it, so a
 * gift reaches the person whose number was typed.
 */
class AppNumberRecipient
{
    public function handle(Request $request, Closure $next): Response
    {
        if ($request->isMethod('post') && $request->path() === 'api/v1/vip/gift') {
            $raw = trim((string) $request->input('user_id', ''));
            if ($raw !== '' && ctype_digit($raw)) {
                $account = User::query()->where('uid', $raw)->value('id');
                if ($account === null) {
                    $account = app(\App\Contracts\DisplayId::class)->resolveSearch($raw);
                }
                if ($account !== null) {
                    $request->merge(['user_id' => (int) $account]);
                }
            }
        }

        return $next($request);
    }
}
