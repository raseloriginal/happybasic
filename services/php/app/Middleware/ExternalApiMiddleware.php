<?php

declare(strict_types=1);

namespace App\Middleware;

use Core\Request;
use Core\Response;

/**
 * Server-to-server gate (Egglaand): `X-Api-Key` must equal EXTERNAL_API_KEY.
 * No key (or a short one) in .env = the external API is switched off.
 */
final class ExternalApiMiddleware
{
    public function handle(Request $request, callable $next): Response
    {
        $key = (string) env('EXTERNAL_API_KEY', '');
        if (strlen($key) < 32 || !hash_equals($key, (string) $request->header('X-Api-Key', ''))) {
            return Response::json(['ok' => false, 'message' => 'Invalid API key.'], 401);
        }

        return $next($request);
    }
}
