<?php

declare(strict_types=1);

namespace App\Controllers\Admin;

use App\Services\Push;
use Core\Auth;
use Core\Database;
use Core\Request;
use Core\Response;

/**
 * Instant Talk — the admin side of live voice. The admin opens a listen session to a partner / SR / DSR;
 * their app turns on the microphone and streams it back over WebRTC. Signaling (offer / answer / ICE)
 * rides on the existing realtime channels:
 *   admin  -> worker   published to  user:<workerUserId>   (app already listens on /rt/app)
 *   worker -> admin     published to  admin:<adminUserId>   (admin listens on /rt/admin)
 *
 * This only relays signaling; the audio itself goes device-to-device (or through TURN), never through PHP.
 */
final class InstantTalkController extends AdminController
{
    /** Signaling messages the admin may send to a worker. */
    private const KINDS = ['offer', 'ice', 'hangup', 'ping'];

    public function index(): Response
    {
        return $this->view('admin.instant-talk', [
            'title' => 'Instant Talk',
            'activeNav' => 'instant-talk',
            'people' => $this->people(),
            'ice' => (array) config('voice.ice', []),
        ]);
    }

    /** Realtime channel of the signed-in admin (asked by the Node service with the browser's cookie). */
    public function channels(): Response
    {
        return $this->action(fn(): array => ['channels' => ['admin:' . $this->adminId()]]);
    }

    /** Relay one signaling message (or a presence ping) from the admin to a worker. */
    public function signal(Request $request): Response
    {
        return $this->action(function () use ($request): array {
            $kind = (string) $request->input('kind', '');
            if (!in_array($kind, self::KINDS, true)) {
                return ['ok' => false];
            }

            $adminId = $this->adminId();
            if ($kind === 'ping') {
                // Presence: ask every online worker to say it is reachable.
                $channels = array_map(static fn(int $id): string => "user:{$id}", $this->workerUserIds());
                Push::publish($channels, 'rtc', ['from' => $adminId, 'kind' => 'ping']);
                return ['sent' => count($channels)];
            }

            $to = (int) $request->input('to', 0);
            if (!in_array($to, $this->workerUserIds(), true)) {
                return ['ok' => false, 'message' => 'Unknown recipient.'];
            }
            Push::publish(["user:{$to}"], 'rtc', [
                'from' => $adminId,
                'call' => (string) $request->input('call', ''),
                'kind' => $kind,
                'sdp' => $request->input('sdp'),
                'candidate' => $request->input('candidate'),
            ]);

            return ['ok' => true];
        });
    }

    private function adminId(): int
    {
        return (int) (Auth::user()['id'] ?? 0);
    }

    /** @return list<int> */
    private function workerUserIds(): array
    {
        $rows = Database::getInstance()->fetchAll(
            "SELECT id FROM users WHERE role IN ('partner', 'sr', 'dsr') AND status = 'active' AND deleted_at IS NULL"
        );

        return array_map(static fn(array $r): int => (int) $r['id'], $rows);
    }

    /** The people the admin can call, with a readable label and role. @return list<array<string, mixed>> */
    private function people(): array
    {
        $rows = Database::getInstance()->fetchAll(
            "SELECT u.id, u.name, u.phone, u.role,
                    p.name  AS partner_name,
                    s.code  AS sr_code,  s.area AS sr_area, sc.name AS sr_company,
                    dm.code AS dm_code,  dp.name AS dm_partner
             FROM users u
             LEFT JOIN partners p      ON p.user_id = u.id  AND p.deleted_at IS NULL
             LEFT JOIN salesmen s      ON s.user_id = u.id  AND s.deleted_at IS NULL
             LEFT JOIN companies sc    ON sc.id = s.company_id
             LEFT JOIN delivery_men dm ON dm.user_id = u.id AND dm.deleted_at IS NULL
             LEFT JOIN partners dp     ON dp.id = dm.partner_id
             WHERE u.role IN ('partner', 'sr', 'dsr') AND u.status = 'active' AND u.deleted_at IS NULL
             ORDER BY FIELD(u.role, 'partner', 'sr', 'dsr'), u.name"
        );

        $label = [
            'partner' => ['badge' => 'Partner', 'tone' => 'partner'],
            'sr' => ['badge' => 'SR', 'tone' => 'sr'],
            'dsr' => ['badge' => 'DSR', 'tone' => 'dsr'],
        ];

        return array_map(static function (array $r) use ($label): array {
            $role = (string) $r['role'];
            $sub = match ($role) {
                'partner' => trim((string) ($r['partner_name'] ?? '')) ?: 'Partner',
                'sr' => trim(implode(' · ', array_filter([$r['sr_code'], $r['sr_company'], $r['sr_area']]))),
                'dsr' => trim(implode(' · ', array_filter([$r['dm_code'], $r['dm_partner']]))),
                default => '',
            };

            return [
                'id' => (int) $r['id'],
                'name' => (string) ($r['name'] ?? ''),
                'phone' => (string) ($r['phone'] ?? ''),
                'role' => $role,
                'badge' => $label[$role]['badge'] ?? strtoupper($role),
                'tone' => $label[$role]['tone'] ?? 'sr',
                'sub' => $sub,
            ];
        }, $rows);
    }
}
