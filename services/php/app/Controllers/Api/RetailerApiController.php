<?php

declare(strict_types=1);

namespace App\Controllers\Api;

use App\Controllers\Concerns\JsonActions;
use App\Middleware\RetailerAuthMiddleware;
use App\Models\RetailerPortal;
use App\Support\HttpError;
use Core\Controller;
use Core\Database;
use Core\Request;
use Core\Response;

/** Retailer (shop) app screens: today's goods, history, invoices and notifications. Read-only. */
final class RetailerApiController extends Controller
{
    use JsonActions;

    public function today(): Response
    {
        return $this->action(function (): array {
            $r = RetailerAuthMiddleware::retailer();
            $events = RetailerPortal::notifications($r['ids'], $r['seen_at']);

            return [
                'date' => date('Y-m-d'),
                'shop' => ['name' => $r['name'], 'address' => $r['address'], 'phone' => $r['phone']],
                'day' => RetailerPortal::day($r['ids'], date('Y-m-d')),
                'unread' => count(array_filter($events, static fn(array $e): bool => $e['unread'])),
            ];
        });
    }

    /** Day rows; `range` = 7 | 30 | month (with `month` = Y-m, default this month). No range = last 60 days (old apps). */
    public function history(Request $request): Response
    {
        return $this->action(function () use ($request): array {
            $ids = RetailerAuthMiddleware::retailer()['ids'];
            $range = (string) $request->query('range', '');
            if ($range === '') {
                return ['rows' => RetailerPortal::history($ids), 'week' => RetailerPortal::weekSummary($ids)];
            }
            $today = date('Y-m-d');
            if ($range === 'month') {
                $m = (string) $request->query('month', date('Y-m'));
                $d = \DateTime::createFromFormat('!Y-m', $m);
                if ($d === false || $d->format('Y-m') !== $m) {
                    throw new HttpError('মাস সঠিক নয়।', 422);
                }
                $from = $d->format('Y-m-01');
                $to = min($d->format('Y-m-t'), $today);
            } else {
                $from = date('Y-m-d', strtotime('-' . ($range === '30' ? 29 : 6) . ' days'));
                $to = $today;
            }
            $rows = RetailerPortal::history($ids, $from, $to);
            $profits = array_filter(array_column($rows, 'profit'), static fn($v): bool => $v !== null);

            return [
                'rows' => $rows,
                'range' => $range,
                'month' => substr($from, 0, 7),
                'month_label' => RetailerPortal::monthLabel($range === 'month' ? $from : $today),
                'bought' => round(array_sum(array_column($rows, 'total')), 2),
                'profit' => $profits ? round(array_sum($profits), 2) : null,
                'deliveries' => array_sum(array_column($rows, 'deliveries')),
            ];
        });
    }

    /** Orders (with invoice lines and totals) of one date. */
    public function day(Request $request): Response
    {
        return $this->action(function () use ($request): array {
            $r = RetailerAuthMiddleware::retailer();
            $date = (string) $request->query('date', date('Y-m-d'));
            $d = \DateTime::createFromFormat('!Y-m-d', $date);
            if ($d === false || $d->format('Y-m-d') !== $date) {
                throw new HttpError('তারিখ সঠিক নয়।', 422);
            }

            return ['date' => $date, 'date_label' => RetailerPortal::dateLabel($date)] + RetailerPortal::day($r['ids'], $date);
        });
    }

    public function notifications(): Response
    {
        return $this->action(function (): array {
            $r = RetailerAuthMiddleware::retailer();
            $events = RetailerPortal::notifications($r['ids'], $r['seen_at']);

            return ['events' => $events, 'unread' => count(array_filter($events, static fn(array $e): bool => $e['unread']))];
        });
    }

    public function markSeen(): Response
    {
        return $this->action(function (): array {
            Database::getInstance()->execute('UPDATE users SET notif_seen_at = NOW() WHERE id = ?', [RetailerAuthMiddleware::retailer()['user_id']]);

            return [];
        });
    }
}
