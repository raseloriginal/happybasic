<?php

declare(strict_types=1);

namespace App\Models;

use App\Support\HttpError;
use Core\Database;

/**
 * Admin retailer profiling: read-only, rule-based (no AI). A "visit" = one day the shop bought something;
 * only delivered sales count as purchases. Due comes from orders minus collections (Due::shopBalances),
 * never from retailers.due_balance.
 */
final class RetailerProfile
{
    private const SOLD = "('delivered','due','partial')";

    private static function db(): Database
    {
        return Database::getInstance();
    }

    /** Every shop with its numbers, score and grade. @return array<int, array<string, mixed>> id => row */
    public static function all(): array
    {
        $visits = [];
        foreach (self::db()->fetchAll(
            'SELECT retailer_id, order_date, SUM(delivered_sr_total) AS amt, SUM(damage_amount) AS damage
             FROM orders WHERE retailer_id IS NOT NULL AND status IN ' . self::SOLD . '
             GROUP BY retailer_id, order_date ORDER BY order_date'
        ) as $r) {
            $visits[(int) $r['retailer_id']][$r['order_date']] = ['amt' => (float) $r['amt'], 'damage' => (float) $r['damage']];
        }

        $counts = [];
        foreach (self::db()->fetchAll(
            "SELECT retailer_id, COUNT(*) AS n, SUM(status = 'cancelled') AS cancelled FROM orders
             WHERE retailer_id IS NOT NULL GROUP BY retailer_id"
        ) as $r) {
            $counts[(int) $r['retailer_id']] = [(int) $r['n'], (int) $r['cancelled']];
        }

        $dues = [];
        foreach (self::db()->fetchAll('SELECT id FROM partners') as $p) {
            foreach (Due::shopBalances((int) $p['id']) as $rid => $amount) {
                $dues[$rid] = ($dues[$rid] ?? 0) + $amount;
            }
        }

        $totals = array_map(static fn(array $v): float => array_sum(array_column($v, 'amt')), $visits);
        $ranked = array_values($totals);
        sort($ranked);

        $out = [];
        foreach (self::db()->fetchAll(
            'SELECT id, name, owner_name, phone, address, lat, lng, photo_path, status, created_at, created_by_sr_id FROM retailers ORDER BY name'
        ) as $shop) {
            $id = (int) $shop['id'];
            $mine = $visits[$id] ?? [];
            [$orders, $cancelled] = $counts[$id] ?? [0, 0];
            $rank = $mine === [] ? 0.0 : (count(array_filter($ranked, static fn(float $t): bool => $t <= $totals[$id])) / count($ranked));
            $out[$id] = $shop + self::measure($mine, (float) ($dues[$id] ?? 0), $orders, $cancelled, $rank);
        }

        return $out;
    }

    /**
     * @param array<string, array{amt:float, damage:float}> $visits date => totals, oldest first
     * @return array<string, mixed>
     */
    private static function measure(array $visits, float $due, int $orders, int $cancelled, float $rank): array
    {
        $dates = array_keys($visits);
        $n = count($dates);
        $total = array_sum(array_column($visits, 'amt'));
        $last = $n ? $dates[$n - 1] : null;
        $since = $last ? self::days($last, date('Y-m-d')) : null;

        $gaps = [];
        for ($i = 1; $i < $n; $i++) {
            $gaps[] = self::days($dates[$i - 1], $dates[$i]);
        }
        sort($gaps);
        $cycle = $gaps === [] ? null : max(1, $gaps[intdiv(count($gaps), 2)]); // median gap

        // Predictions need at least 3 visits
        $next = $n >= 3 ? date('Y-m-d', strtotime("{$last} +{$cycle} days")) : null;

        $recent = 0.0;
        foreach ($visits as $date => $v) {
            if (self::days($date, date('Y-m-d')) <= 90) {
                $recent += $v['amt'];
            }
        }
        $months = $n ? min(3, max(1, (int) ceil((self::days($dates[0], date('Y-m-d')) + 1) / 30))) : 1;

        $segment = match (true) {
            $n === 0 => 'new',
            $since > ($cycle !== null && $n >= 3 ? max(14, $cycle * 2) : 30) => ($since > 90 ? 'lost' : 'risk'),
            default => 'active',
        };

        $score = null;
        $parts = [];
        if ($n > 0) {
            $expected = $cycle ?? 14;
            $parts = [
                'টাকা শোধ' => [(int) round(40 * ($total > 0 ? max(0, 1 - $due / $total) : 1)), 40],
                'নিয়মিত কেনা' => [(int) round(25 * min(1, $n / 5) * max(0, min(1, 1 - ($since - $expected * 1.5) / ($expected * 2.5)))), 25],
                'কেনার পরিমাণ' => [(int) round(25 * $rank), 25],
                'কম ড্যামেজ/বাতিল' => [(int) round(10 * max(0, 1 - ($cancelled / max(1, $orders)) - ($total > 0 ? array_sum(array_column($visits, 'damage')) / $total : 0))), 10],
            ];
            $score = array_sum(array_column($parts, 0));
        }

        return [
            'visits' => $n,
            'orders' => $orders,
            'cancelled' => $cancelled,
            'total' => $total,
            'avg' => $n ? $total / $n : 0.0,
            'due' => $due,
            'first' => $dates[0] ?? null,
            'last' => $last,
            'since' => $since,
            'cycle' => $cycle,
            'next' => $next,
            'forecast' => $n >= 3 ? $recent / $months : null,
            'segment' => $segment,
            'score' => $score,
            'parts' => $parts,
            'grade' => $score === null ? '—' : ($score >= 75 ? 'A' : ($score >= 55 ? 'B' : ($score >= 35 ? 'C' : 'D'))),
        ];
    }

    private static function days(string $from, string $to): int
    {
        return (int) round((strtotime($to) - strtotime($from)) / 86400);
    }

    /**
     * Likely duplicates: active shops within 50 m whose names look alike, grouped.
     *
     * @return list<list<array<string, mixed>>> each shop carries 'metres' from the group's first shop
     */
    public static function duplicates(): array
    {
        $shops = array_values(array_filter(self::all(), static fn(array $s): bool => $s['status'] === 'active'));
        usort($shops, static fn(array $a, array $b): int => $a['lat'] <=> $b['lat']);
        $keys = array_map(static fn(array $s): string => self::nameKey((string) $s['name']), $shops);
        $metres = static fn(array $a, array $b): float => hypot(
            ($a['lat'] - $b['lat']) * 111320,
            ($a['lng'] - $b['lng']) * 111320 * cos(deg2rad((float) $a['lat']))
        );

        // Every member must match the group's first shop (the busiest one), so unlike names never chain together
        $order = array_keys($shops);
        usort($order, static fn(int $a, int $b): int => [$shops[$b]['orders'], $shops[$a]['id']] <=> [$shops[$a]['orders'], $shops[$b]['id']]);
        $taken = [];
        $groups = [];
        $n = count($shops);
        foreach ($order as $i) {
            if (isset($taken[$i])) {
                continue;
            }
            $group = [['metres' => 0] + $shops[$i]];
            // sorted by latitude, so only neighbours can be within 50 m (0.00045 degrees)
            foreach ([-1, 1] as $step) {
                for ($j = $i + $step; $j >= 0 && $j < $n && abs($shops[$j]['lat'] - $shops[$i]['lat']) <= 0.00045; $j += $step) {
                    $away = $metres($shops[$i], $shops[$j]);
                    if (!isset($taken[$j]) && $away <= 50 && self::alike($keys[$i], $keys[$j])) {
                        $group[] = ['metres' => (int) round($away)] + $shops[$j];
                        $taken[$j] = true;
                    }
                }
            }
            if (count($group) > 1) {
                $taken[$i] = true;
                $groups[] = $group;
            }
        }
        usort($groups, static fn(array $a, array $b): int => count($b) <=> count($a));

        return $groups;
    }

    /** Name without spacing, punctuation and the words half the shops share. */
    private static function nameKey(string $name): string
    {
        $name = mb_strtolower($name);
        $name = (string) (preg_replace('/(?<=\S)\s+\S+\s+(বাজার|মোড়|মার্কেট|bazar|bazaar|mor|market)\s*$/u', '', $name) ?? $name);
        $core = preg_replace('/\b(store|stores|shop|traders?|enterprise|general|variety|departmental|brothers|mudi)\b|স্টোর|ষ্টোর|দোকান|ট্রেডার্স|এন্টারপ্রাইজ|ভ্যারাইটিজ|জেনারেল|ব্রাদার্স|মুদি/u', '', $name);
        $strip = static fn(string $s): string => (string) preg_replace('/[^\p{L}\p{M}\p{N}]+/u', '', $s);

        return $strip((string) $core) ?: $strip($name);
    }

    private static function alike(string $a, string $b): bool
    {
        if ($a === '' || $b === '') {
            return false;
        }
        // similar_text() counts bytes and Bangla letters share theirs: give every letter one byte first
        $map = [];
        $code = static function (string $word) use (&$map): string {
            return implode('', array_map(static function (string $c) use (&$map): string {
                return $map[$c] ??= chr(count($map) % 255 + 1);
            }, mb_str_split($word)));
        };
        similar_text($code($a), $code($b), $percent);

        return $percent >= 80 || (min(mb_strlen($a), mb_strlen($b)) >= 4 && (str_contains($a, $b) || str_contains($b, $a)));
    }

    /** Everything the profile page shows. @return array<string, mixed> */
    public static function detail(int $id): array
    {
        $all = self::all();
        $shop = $all[$id] ?? throw new HttpError('Retailer not found.', 404);
        $db = self::db();

        $orders = $db->fetchAll(
            'SELECT o.id, o.order_code, o.order_date, o.status, o.is_ready_sale, o.order_sr_total, o.delivered_sr_total,
                    o.damage_amount, o.paid_amount, o.due_amount, o.platform_fee_amount, o.cancel_reason, o.delivered_at,
                    p.name AS partner, c.name AS company, s.name AS sr
             FROM orders o JOIN partners p ON p.id = o.partner_id JOIN companies c ON c.id = o.company_id
             LEFT JOIN salesmen s ON s.id = o.sr_id
             WHERE o.retailer_id = ? ORDER BY o.order_date DESC, o.id DESC',
            [$id]
        );

        $items = $db->fetchAll(
            'SELECT o.order_date, o.status, oi.product_id, pr.name, oi.ordered_pcs, oi.delivered_pcs, oi.delivered_pcs * oi.sr_rate_pc AS amt
             FROM order_items oi JOIN orders o ON o.id = oi.order_id JOIN products pr ON pr.id = oi.product_id
             WHERE o.retailer_id = ? AND o.status IN ' . self::SOLD,
            [$id]
        );

        $products = [];
        $byDate = [];
        $short = 0;
        foreach ($items as $i) {
            $pid = (int) $i['product_id'];
            $products[$pid] ??= ['name' => $i['name'], 'pcs' => 0, 'amt' => 0.0];
            $products[$pid]['pcs'] += (int) $i['delivered_pcs'];
            $products[$pid]['amt'] += (float) $i['amt'];
            $short += max(0, (int) $i['ordered_pcs'] - (int) $i['delivered_pcs']);
            if ((int) $i['delivered_pcs'] > 0) {
                $byDate[$i['order_date']][$pid] = ($byDate[$i['order_date']][$pid] ?? 0) + (int) $i['delivered_pcs'];
            }
        }
        uasort($products, static fn(array $a, array $b): int => $b['amt'] <=> $a['amt']);

        // Likely next basket: products in at least 40% of the last 5 visits, at their average quantity
        krsort($byDate);
        $lastFive = array_slice($byDate, 0, 5);
        $seen = [];
        foreach ($lastFive as $basket) {
            foreach ($basket as $pid => $pcs) {
                $seen[$pid][] = $pcs;
            }
        }
        $basket = [];
        foreach ($shop['visits'] >= 3 ? $seen : [] as $pid => $qty) {
            $chance = count($qty) / count($lastFive);
            if ($chance >= 0.4) {
                $basket[] = ['name' => $products[$pid]['name'], 'pcs' => (int) round(array_sum($qty) / count($qty)), 'chance' => (int) round($chance * 100)];
            }
        }
        usort($basket, static fn(array $a, array $b): int => $b['chance'] <=> $a['chance']);

        $months = [];
        for ($m = 11; $m >= 0; $m--) {
            $months[date('Y-m', strtotime(date('Y-m-01') . " -{$m} months"))] = 0.0;
        }
        $split = ['partner' => [], 'company' => [], 'sr' => []];
        $fee = 0.0;
        foreach ($orders as $o) {
            if (!in_array($o['status'], ['delivered', 'due', 'partial'], true)) {
                continue;
            }
            $amt = (float) $o['delivered_sr_total'];
            $month = substr($o['order_date'], 0, 7);
            if (isset($months[$month])) {
                $months[$month] += $amt;
            }
            $fee += (float) $o['platform_fee_amount'];
            foreach (['partner' => $o['partner'], 'company' => $o['company'], 'sr' => $o['sr'] ?? 'রেডি সেল'] as $key => $label) {
                $split[$key][$label] = ($split[$key][$label] ?? 0) + $amt;
            }
        }
        array_walk($split, static fn(array &$s) => arsort($s));

        // Due per partner + oldest unpaid bill (payments are assumed to clear the oldest bill first)
        $dues = [];
        $oldest = null;
        foreach ($db->fetchAll('SELECT p.id, p.name, l.amount AS due_limit FROM partners p LEFT JOIN due_limits l ON l.partner_id = p.id AND l.retailer_id = ?', [$id]) as $p) {
            $amount = Due::shopBalances((int) $p['id'], 0, $id)[$id] ?? 0.0;
            if ($amount <= 0 && $p['due_limit'] === null) {
                continue;
            }
            $dues[] = ['partner' => $p['name'], 'due' => $amount, 'limit' => $p['due_limit']];
            $left = $amount;
            foreach ($orders as $o) { // newest first
                if ($left <= 0.004) {
                    break;
                }
                if ($o['partner'] === $p['name'] && (float) $o['due_amount'] > 0) {
                    $left -= (float) $o['due_amount'];
                    $age = self::days($o['order_date'], date('Y-m-d'));
                    $oldest = max($oldest ?? 0, $age);
                }
            }
        }

        $collections = $db->fetchAll(
            "SELECT c.collected_at AS at, c.amount, 'DSR আদায়' AS how, p.name AS partner
             FROM retailer_due_collections c JOIN trips t ON t.id = c.trip_id JOIN partners p ON p.id = t.partner_id
             WHERE c.retailer_id = ?
             UNION ALL
             SELECT e.created_at, e.amount, IF(e.kind = 'collect', 'পার্টনার আদায়', 'মাল ফেরত'), p.name
             FROM due_entries e JOIN orders o ON o.id = e.order_id JOIN partners p ON p.id = e.partner_id
             WHERE o.retailer_id = ?
             ORDER BY at DESC",
            [$id, $id]
        );

        $damages = $db->fetchAll(
            'SELECT d.created_at, d.qty_pcs, d.amount, d.note, pr.name AS product, c.name AS company
             FROM delivery_damages d JOIN products pr ON pr.id = d.product_id JOIN companies c ON c.id = d.company_id
             WHERE d.retailer_id = ? ORDER BY d.created_at DESC',
            [$id]
        );

        // Cross-sell: what shops within about 1 km buy and this one never has
        $suggest = $db->fetchAll(
            'SELECT pr.id, pr.name, COUNT(DISTINCT o.retailer_id) AS shops
             FROM retailers r JOIN orders o ON o.retailer_id = r.id JOIN order_items oi ON oi.order_id = o.id AND oi.delivered_pcs > 0
             JOIN products pr ON pr.id = oi.product_id AND pr.status = \'active\'
             WHERE r.id <> ? AND r.lat BETWEEN ? AND ? AND r.lng BETWEEN ? AND ? AND o.status IN ' . self::SOLD . '
             GROUP BY pr.id, pr.name ORDER BY shops DESC LIMIT 30',
            [$id, $shop['lat'] - 0.009, $shop['lat'] + 0.009, $shop['lng'] - 0.01, $shop['lng'] + 0.01]
        );
        $suggest = array_slice(array_values(array_filter($suggest, static fn(array $s): bool => !isset($products[(int) $s['id']]))), 0, 5);

        $phone = $shop['phone'] ? Retailer::phoneKey((string) $shop['phone']) : '';
        $twins = array_slice(array_values(array_filter($all, static fn(array $r): bool => (int) $r['id'] !== $id && $r['status'] === 'active' && (
            ($phone !== '' && $r['phone'] && Retailer::phoneKey((string) $r['phone']) === $phone)
            || (abs($r['lat'] - $shop['lat']) < 0.00015 && abs($r['lng'] - $shop['lng']) < 0.00015)
        ))), 0, 8);

        $events = [['at' => $shop['created_at'], 'kind' => 'যোগ', 'text' => 'দোকান যোগ হয়েছে']];
        foreach ($orders as $o) {
            $events[] = ['at' => $o['order_date'], 'kind' => $o['status'] === 'cancelled' ? 'বাতিল' : 'অর্ডার',
                'text' => "{$o['order_code']} · {$o['company']} · ৳" . number_format((float) ($o['delivered_sr_total'] > 0 ? $o['delivered_sr_total'] : $o['order_sr_total']))];
        }
        foreach ($collections as $c) {
            $events[] = ['at' => $c['at'], 'kind' => 'আদায়', 'text' => "{$c['how']} ৳" . number_format((float) $c['amount']) . " · {$c['partner']}"];
        }
        foreach ($damages as $d) {
            $events[] = ['at' => $d['created_at'], 'kind' => 'ড্যামেজ', 'text' => "{$d['product']} · {$d['qty_pcs']} পিস"];
        }
        usort($events, static fn(array $a, array $b): int => strcmp((string) $b['at'], (string) $a['at']));

        return [
            'shop' => $shop,
            'orders' => $orders,
            'products' => array_values($products),
            'basket' => array_slice($basket, 0, 8),
            'months' => $months,
            'split' => $split,
            'fee' => $fee,
            'short' => $short,
            'dues' => $dues,
            'oldest' => $oldest,
            'limit' => $shop['score'] !== null && $shop['score'] >= 55 ? (int) (round($shop['avg'] * $shop['score'] / 100 / 100) * 100) : 0,
            'collections' => $collections,
            'damages' => $damages,
            'suggest' => $suggest,
            'twins' => $twins,
            'events' => array_slice($events, 0, 200),
            'sr' => $shop['created_by_sr_id'] ? ($db->fetch('SELECT name FROM salesmen WHERE id = ?', [$shop['created_by_sr_id']])['name'] ?? null) : null,
        ];
    }
}
