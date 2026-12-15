<?php

declare(strict_types=1);

namespace App\Controllers\Api;

use App\Controllers\Concerns\JsonActions;
use App\Middleware\ApiAuthMiddleware;
use App\Services\Push;
use Core\Controller;
use Core\Database;
use Core\Request;
use Core\Response;

/**
 * Instant Talk — the app side of live voice. The admin opens a listen session; the app answers with its
 * microphone over WebRTC. This endpoint only relays the app's signaling (answer / ICE / presence) back to
 * the admin who started the call; the audio itself never touches PHP.
 *
 * The app learns it is being called through the `rtc` event on its own `user:<id>` realtime channel
 * (see [AuthController::channels] and [Realtime]); it replies here.
 */
final class RtcController extends Controller
{
    use JsonActions;

    private const KINDS = ['answer', 'ice', 'hangup', 'pong'];

    /** ICE servers (STUN, and TURN once configured) the app uses to connect. */
    public function config(): Response
    {
        return $this->action(fn(): array => ['ice' => array_values((array) config('voice.ice', []))]);
    }

    /** Relay one signaling message from the app back to the admin who is calling it. */
    public function signal(Request $request): Response
    {
        return $this->action(function () use ($request): array {
            $kind = (string) $request->input('kind', '');
            if (!in_array($kind, self::KINDS, true)) {
                return ['ok' => false];
            }

            $to = (int) $request->input('to', 0);
            if (!$this->isAdmin($to)) {
                return ['ok' => false, 'message' => 'Unknown recipient.'];
            }

            Push::publish(["admin:{$to}"], 'rtc', [
                'from' => (int) ApiAuthMiddleware::user()['id'],
                'call' => (string) $request->input('call', ''),
                'kind' => $kind,
                'sdp' => $request->input('sdp'),
                'candidate' => $request->input('candidate'),
            ]);

            return ['ok' => true];
        });
    }

    private function isAdmin(int $userId): bool
    {
        if ($userId <= 0) {
            return false;
        }
        $row = Database::getInstance()->fetch(
            "SELECT id FROM users WHERE id = ? AND role = 'admin' AND status = 'active' AND deleted_at IS NULL",
            [$userId]
        );

        return $row !== null;
    }
}
