<?php

declare(strict_types=1);

namespace App\Models;

use App\Support\Bn;
use Core\Database;

/**
 * SR app bell: what happened to the SR's own orders in the last 14 days, built from the orders themselves
 * (no extra table). Events: van left with the orders, shop took the goods (full / less), order cancelled at delivery.
 */
final class SrNotifications
{
    /** @return list<array<string, mixed>> */
    public static function forSr(int $srId, ?string $seenAt): array
    {
        $db = Database::getInstance();
        $since = date('Y-m-d H:i:s', strtotime('-14 days'));
        $ev = [];

        foreach ($db->fetchAll(
            "SELECT t.id, MAX(t.dispatched_at) AS at, MAX(dm.name) AS dm, COUNT(DISTINCT o.retailer_id) AS shops, SUM(o.order_sr_total) AS total
             FROM orders o JOIN trips t ON t.id = o.trip_id LEFT JOIN delivery_men dm ON dm.id = t.dsr_id
             WHERE o.sr_id = ? AND o.status <> 'cancelled' AND t.dispatched_at >= ?
             GROUP BY t.id",
            [$srId, $since]
        ) as $r) {
            $ev[] = ['kind' => 'onway', 'at' => $r['at'],
                'title' => ($r['dm'] ?: 'ডেলিভারি ম্যান') . ' মাল নিয়ে বের হয়েছে',
                'sub' => Bn::digits((string) $r['shops']) . 'টি দোকান · ' . self::money((float) $r['total'])];
        }

        foreach ($db->fetchAll(
            "SELECT id, order_date, retailer_name_snapshot AS shop, status, order_sr_total, delivered_sr_total, delivered_at AS at
             FROM orders WHERE sr_id = ? AND status IN ('delivered', 'due', 'partial') AND delivered_at >= ?",
            [$srId, $since]
        ) as $r) {
            $less = (float) $r['delivered_sr_total'] < (float) $r['order_sr_total'] - 0.009;
            $ev[] = ['kind' => $less ? 'partial' : 'delivered', 'at' => $r['at'], 'order_id' => (int) $r['id'], 'date' => $r['order_date'],
                'title' => $r['shop'] . ($less ? ' · কম নিয়েছে' : ' · ডেলিভারি হয়েছে'),
                'sub' => self::money((float) $r['delivered_sr_total']) . ($less ? ' / অর্ডার ' . self::money((float) $r['order_sr_total']) : '')];
        }

        // Cancelled once it was on a trip = cancelled at the shop by the delivery man (SR's own cancels have no trip).
        foreach ($db->fetchAll(
            "SELECT id, order_date, retailer_name_snapshot AS shop, order_sr_total, cancel_reason, updated_at AS at
             FROM orders WHERE sr_id = ? AND status = 'cancelled' AND trip_id IS NOT NULL AND updated_at >= ?",
            [$srId, $since]
        ) as $r) {
            $ev[] = ['kind' => 'cancelled', 'at' => $r['at'], 'order_id' => (int) $r['id'], 'date' => $r['order_date'],
                'title' => $r['shop'] . ' · অর্ডার বাতিল',
                'sub' => self::money((float) $r['order_sr_total']) . ($r['cancel_reason'] ? ' · ' . $r['cancel_reason'] : '')];
        }

        usort($ev, static fn(array $a, array $b): int => strcmp((string) $b['at'], (string) $a['at']));
        $seen = $seenAt !== null ? strtotime($seenAt) : 0;
        $today = date('Y-m-d');
        $yesterday = date('Y-m-d', strtotime('-1 day'));

        return array_map(static function (array $e) use ($seen, $today, $yesterday): array {
            $ts = strtotime((string) $e['at']);
            $day = date('Y-m-d', $ts);
            $e['unread'] = $ts > $seen;
            $e['group'] = $day === $today ? 'আজ' : ($day === $yesterday ? 'গতকাল' : RetailerPortal::dateLabel($day));
            $e['when'] = $day === $today && time() - $ts < 60 ? 'এইমাত্র' : Bn::digits(date('g:i', $ts));

            return $e;
        }, array_slice($ev, 0, 50));
    }

    public static function unread(int $srId, ?string $seenAt): int
    {
        return count(array_filter(self::forSr($srId, $seenAt), static fn(array $e): bool => $e['unread']));
    }

    private static function money(float $v): string
    {
        return '৳' . Bn::digits(number_format($v));
    }
}
