<?php

declare(strict_types=1);

namespace App\Models;

use App\Support\HttpError;
use App\Support\Phone;
use Core\Database;

/**
 * DSR side of a dispatched trip: retailer stops (all trip orders of one retailer), delivery,
 * cancellation, damage returns, payment + old-due collection, ready sale and trip expenses.
 *
 * Per order (1 company):  delivered_sr_total − damage_amount = bill;  bill = paid_amount + due_amount.
 * damage_amount = damage taken off this bill + earlier shop credit used (shop_credits kind "use").
 * Cash for a stop = Σ paid_amount + old due collected (retailer_due_collections) + shop_credits kind "advance".
 * Stock return, retailer due balances and the SR O/C ledger are applied on partner approval (TripSettlement).
 */
final class DsrDelivery
{
    public const CANCEL_REASONS = [
        'Shop Closed',
        'Owner / Decision Maker Not Available',
        'Insufficient Cash / Credit Issue',
        'Old Due Not Cleared',
        'Ordered by Mistake',
        'Stock Not Needed Now',
        'Already Bought from Another Supplier',
        'Price Disagreement',
        'Wanted Different Product / Size',
        'Product Damaged / Expired in Van',
        'Wrong Product Loaded',
        'Shop Not Found / Wrong Location',
        'Delivery Too Late',
        'Road / Area Not Accessible',
        'Other',
    ];

    public const EXPENSE_CATEGORIES = ['Fuel', 'Helper', 'Food', 'Toll & Parking', 'Van Repair', 'Mobile / Communication', 'Other'];

    private static function db(): Database
    {
        return Database::getInstance();
    }

    // ------------------------------------------------------------------ trip

    /** @param array<string, mixed> $t @return array<string, mixed> */
    private static function formatTrip(array $t): array
    {
        return [
            'id' => (int) $t['id'],
            'code' => $t['trip_code'],
            'date' => $t['trip_date'],
            'partner_id' => (int) $t['partner_id'],
            'status_key' => $t['status'],
            'editable' => $t['status'] === 'dispatched',
            'settlement_status' => $t['settlement_status'],
            'review_note' => $t['review_note'],
            'dispatched_at' => $t['dispatched_at'],
            'sr_ids' => array_map('intval', array_filter(explode(',', (string) $t['sr_ids']))),
        ];
    }

    /** The DSR's open trip (dispatched or waiting for review), with its settlement row if any. */
    public static function activeTrip(int $dsrId): ?array
    {
        $t = self::db()->fetch(
            "SELECT t.*, ts.status AS settlement_status, ts.review_note,
                    (SELECT GROUP_CONCAT(x.sr_id) FROM trip_srs x WHERE x.trip_id = t.id) AS sr_ids
             FROM trips t LEFT JOIN trip_settlements ts ON ts.trip_id = t.id
             WHERE t.dsr_id = ? AND t.status IN ('dispatched', 'in_review')
             ORDER BY t.trip_date DESC, t.id DESC LIMIT 1",
            [$dsrId]
        );

        return $t === null ? null : self::formatTrip($t);
    }

    /** Any dispatched, in-review, or settled trip assigned to this DSR on the given date (YYYY-MM-DD). */
    public static function tripForDate(int $dsrId, string $date): ?array
    {
        $t = self::db()->fetch(
            "SELECT t.*, ts.status AS settlement_status, ts.review_note,
                    (SELECT GROUP_CONCAT(x.sr_id) FROM trip_srs x WHERE x.trip_id = t.id) AS sr_ids
             FROM trips t LEFT JOIN trip_settlements ts ON ts.trip_id = t.id
             WHERE t.dsr_id = ? AND t.trip_date = ? AND t.status IN ('dispatched', 'in_review', 'settled')
             ORDER BY FIELD(t.status, 'dispatched', 'in_review', 'settled'), t.id DESC LIMIT 1",
            [$dsrId, $date]
        );

        return $t === null ? null : self::formatTrip($t);
    }

    /** @return array<string, mixed> open trip that the DSR may still change */
    public static function editableTrip(int $dsrId): array
    {
        $trip = self::activeTrip($dsrId);
        if ($trip === null) {
            throw new HttpError('You have no dispatched trip.', 422);
        }
        if (!$trip['editable']) {
            throw new HttpError('This trip is submitted for settlement and waiting for partner review.', 422);
        }

        return $trip;
    }

    /** @return array<int, array<string, mixed>> van stock per product_id with live delivered / available */
    public static function vanStock(int $tripId): array
    {
        $rows = self::db()->fetchAll(
            "SELECT v.*, p.name, p.unit_type, p.qty_per_unit, p.image_path, c.name AS company, p.company_id,
                    (SELECT COALESCE(SUM(oi.delivered_pcs), 0) FROM order_items oi JOIN orders o ON o.id = oi.order_id
                     WHERE o.trip_id = v.trip_id AND oi.product_id = v.product_id AND o.status <> 'cancelled') AS delivered,
                    (SELECT COALESCE(SUM(oi.delivered_pcs), 0) FROM order_items oi JOIN orders o ON o.id = oi.order_id
                     WHERE o.trip_id = v.trip_id AND oi.product_id = v.product_id AND o.is_ready_sale = 1) AS ready_sold,
                    (SELECT COALESCE(SUM(oi.delivery_oc), 0) FROM order_items oi JOIN orders o ON o.id = oi.order_id
                     WHERE o.trip_id = v.trip_id AND oi.product_id = v.product_id AND o.status <> 'cancelled') AS delivery_oc,
                    (SELECT COALESCE(SUM(GREATEST(CAST(oi.ordered_pcs AS SIGNED) - CAST(oi.delivered_pcs AS SIGNED), 0)), 0) FROM order_items oi JOIN orders o ON o.id = oi.order_id
                     WHERE o.trip_id = v.trip_id AND oi.product_id = v.product_id AND o.status <> 'pending' AND o.is_ready_sale = 0) AS returned,
                    (SELECT COALESCE(SUM(dd.qty_pcs), 0) FROM delivery_damages dd WHERE dd.trip_id = v.trip_id AND dd.product_id = v.product_id) AS damaged
             FROM trip_van_stocks v
             JOIN products p ON p.id = v.product_id
             JOIN companies c ON c.id = p.company_id
             WHERE v.trip_id = ? ORDER BY c.name, p.name",
            [$tripId]
        );

        $out = [];
        foreach ($rows as $r) {
            $dispatched = (int) $r['dispatched_pcs'];
            $delivered = (int) $r['delivered'];
            $out[(int) $r['product_id']] = Product::visual((int) $r['product_id'], (string) $r['name'], $r['image_path']) + [
                'id' => (int) $r['product_id'],
                'name' => $r['name'],
                'company' => $r['company'],
                'company_id' => (int) $r['company_id'],
                'unit_type' => $r['unit_type'],
                'qty_per_unit' => (int) $r['qty_per_unit'],
                'base_rate' => (float) ($r['ready_rate_pc'] ?? $r['base_rate_pc']), // ready-sale price
                'ordered_pcs' => (int) $r['ordered_pcs'],
                'dispatched_pcs' => $dispatched,
                'delivered_pcs' => $delivered,
                'ready_sold_pcs' => (int) $r['ready_sold'],
                'available_pcs' => $dispatched - $delivered,
                'delivery_oc' => round((float) $r['delivery_oc'], 2),
                // never more than what is actually left in the van (an order can exceed what was loaded)
                'returned_pcs' => min((int) $r['returned'], max(0, $dispatched - $delivered)),
                'damage_pcs' => (int) $r['damaged'],
            ];
        }

        // per product: which shop ordered how much and how much it got
        foreach (self::db()->fetchAll(
            "SELECT oi.product_id, o.retailer_id, o.status, o.is_ready_sale, r.name AS retailer, r.address,
                    SUM(oi.ordered_pcs) AS ordered, SUM(oi.delivered_pcs) AS delivered
             FROM order_items oi JOIN orders o ON o.id = oi.order_id LEFT JOIN retailers r ON r.id = o.retailer_id
             WHERE o.trip_id = ? GROUP BY oi.product_id, o.retailer_id, o.status, o.is_ready_sale, r.name, r.address
             ORDER BY r.name",
            [$tripId]
        ) as $x) {
            if (!isset($out[(int) $x['product_id']])) {
                continue;
            }
            $out[(int) $x['product_id']]['retailers'][] = [
                'id' => (int) $x['retailer_id'],
                'name' => (string) ($x['retailer'] ?? ''),
                'address' => (string) ($x['address'] ?? ''),
                'status' => $x['status'],
                'ready_sale' => (bool) $x['is_ready_sale'],
                'ordered_pcs' => (int) $x['ordered'],
                'delivered_pcs' => (int) $x['delivered'],
            ];
        }
        foreach ($out as &$p) {
            $p['retailers'] ??= [];
        }
        unset($p);

        return $out;
    }

    /** Keeps trip_van_stocks.delivered_pcs / ready_sale_pcs in step with the orders. */
    private static function syncVan(Database $db, int $tripId): void
    {
        $db->execute(
            "UPDATE trip_van_stocks v SET
                delivered_pcs = (SELECT COALESCE(SUM(oi.delivered_pcs), 0) FROM order_items oi JOIN orders o ON o.id = oi.order_id
                                 WHERE o.trip_id = v.trip_id AND oi.product_id = v.product_id AND o.status <> 'cancelled'),
                ready_sale_pcs = (SELECT COALESCE(SUM(oi.delivered_pcs), 0) FROM order_items oi JOIN orders o ON o.id = oi.order_id
                                  WHERE o.trip_id = v.trip_id AND oi.product_id = v.product_id AND o.is_ready_sale = 1)
             WHERE v.trip_id = ?",
            [$tripId]
        );
    }

    /** One writer at a time per trip, and only while the DSR may still change it. */
    private static function lockTrip(Database $db, int $tripId): void
    {
        if (($db->fetch('SELECT status FROM trips WHERE id = ? FOR UPDATE', [$tripId])['status'] ?? '') !== 'dispatched') {
            throw new HttpError('এই ট্রিপের হিসাব আর খোলা নেই। পেজ রিফ্রেশ করুন।', 422);
        }
    }

    /** Re-check under the lock: another save may have taken the pieces since the first check. @param list<int> $productIds */
    private static function checkVan(Database $db, int $tripId, array $productIds): void
    {
        if ($productIds === []) {
            return;
        }
        $over = $db->fetch(
            'SELECT p.name FROM trip_van_stocks v JOIN products p ON p.id = v.product_id
             WHERE v.trip_id = ? AND v.delivered_pcs > v.dispatched_pcs AND v.product_id IN (' . implode(',', array_map('intval', $productIds)) . ') LIMIT 1',
            [$tripId]
        );
        if ($over !== null) {
            throw new HttpError("{$over['name']}: ভ্যানে এত পিস আর নেই, এইমাত্র অন্য জায়গায় দেওয়া হয়েছে। পেজ রিফ্রেশ করুন।", 422);
        }
    }

    // --------------------------------------------------------- money of a stop

    /** The DSR never collects an old due: it stays with its own day and is paid to the partner (partner panel). */
    private static function collectableDue(array $trip, int $retailerId): float
    {
        return 0.0;
    }

    /**
     * Credit the shops have with this partner: damage / cash above an earlier bill (settled trips), less what
     * other trips already took off a bill. @return array<int, float> retailer id => credit
     */
    private static function shopCredits(array $trip, ?int $retailerId = null): array
    {
        $out = [];
        foreach (self::db()->fetchAll(
            "SELECT c.retailer_id, SUM(CASE WHEN c.kind = 'use' THEN -c.amount WHEN t.status = 'settled' THEN c.amount ELSE 0 END) AS amt
             FROM shop_credits c JOIN trips t ON t.id = c.trip_id
             WHERE c.partner_id = ? AND c.trip_id <> ?" . ($retailerId !== null ? ' AND c.retailer_id = ' . $retailerId : '') . '
             GROUP BY c.retailer_id',
            [$trip['partner_id'], $trip['id']]
        ) as $r) {
            $out[(int) $r['retailer_id']] = max(0.0, round((float) $r['amt'], 2));
        }

        return $out;
    }

    /** @return array{damage:float, advance:float, use:float} credit rows this trip wrote for the shop */
    private static function tripCredit(int $tripId, int $retailerId): array
    {
        $rows = self::db()->fetchAll('SELECT kind, amount FROM shop_credits WHERE trip_id = ? AND retailer_id = ?', [$tripId, $retailerId]);

        return array_map('floatval', array_column($rows, 'amount', 'kind')) + ['damage' => 0.0, 'advance' => 0.0, 'use' => 0.0];
    }

    /** @param array<string, float> $amounts kind => amount (replaces what the trip had for the shop) */
    private static function saveCredit(Database $db, array $trip, int $retailerId, array $amounts): void
    {
        $db->execute('DELETE FROM shop_credits WHERE trip_id = ? AND retailer_id = ?', [$trip['id'], $retailerId]);
        foreach ($amounts as $kind => $amount) {
            if ($amount > 0.004) {
                $db->execute(
                    'INSERT INTO shop_credits (partner_id, trip_id, retailer_id, kind, amount) VALUES (?, ?, ?, ?, ?)',
                    [$trip['partner_id'], $trip['id'], $retailerId, $kind, round($amount, 2)]
                );
            }
        }
    }

    /**
     * Bills of a stop. Damage comes off its own company's order first, then off the shop's other orders, then the
     * shop's earlier credit. Damage above all the bills never touches the cash: it is the shop's credit for next time.
     *
     * @param array<int, float> $srByOrder order id => delivered value
     * @param list<array<string, mixed>> $damages order_id is cleared when that order cannot cover the damage
     * @return array{bills:array<int, array{damage:float, bill:float}>, should_pay:float, surplus:float, credit_used:float}
     */
    private static function bills(array $srByOrder, array &$damages, float $credit): array
    {
        $bills = [];
        foreach ($srByOrder as $oid => $sr) {
            $off = 0.0;
            foreach ($damages as &$dm) {
                if ($dm['order_id'] === $oid) {
                    $take = min($dm['amount'], max(0.0, round($sr - $off, 2)));
                    $off = round($off + $take, 2);
                    if ($take + 0.004 < $dm['amount']) {
                        $dm['order_id'] = null;
                    }
                }
            }
            unset($dm);
            $bills[$oid] = ['damage' => $off, 'bill' => round($sr - $off, 2)];
        }
        $spread = static function (float $left) use (&$bills): float {
            foreach ($bills as &$b) {
                $take = round(min($b['bill'], $left), 2);
                $b['damage'] = round($b['damage'] + $take, 2);
                $b['bill'] = round($b['bill'] - $take, 2);
                $left = round($left - $take, 2);
            }
            unset($b);

            return $left;
        };
        $total = round(array_sum(array_column($damages, 'amount')), 2);
        $surplus = $spread(round(max(0.0, $total - array_sum(array_column($bills, 'damage'))), 2));
        $used = round($credit - $spread($credit), 2);

        return ['bills' => $bills, 'should_pay' => round(array_sum(array_column($bills, 'bill')), 2), 'surplus' => $surplus, 'credit_used' => $used];
    }

    /** @param list<array<string, mixed>> $damages */
    private static function writeDamages(Database $db, int $tripId, int $retailerId, array $damages): void
    {
        $db->execute('DELETE FROM delivery_damages WHERE trip_id = ? AND retailer_id = ?', [$tripId, $retailerId]);
        foreach ($damages as $dm) {
            $db->execute(
                'INSERT INTO delivery_damages (trip_id, order_id, retailer_id, company_id, product_id, qty_pcs, amount, cost_pc) VALUES (?, ?, ?, ?, ?, ?, ?, (SELECT company_price FROM products WHERE id = ?))',
                [$tripId, $dm['order_id'], $retailerId, $dm['company_id'], $dm['product_id'], $dm['pcs'], $dm['amount'], $dm['product_id']]
            );
        }
    }

    private static function writeOldDue(Database $db, int $tripId, int $retailerId, float $amount): void
    {
        $db->execute('DELETE FROM retailer_due_collections WHERE trip_id = ? AND retailer_id = ?', [$tripId, $retailerId]);
        if ($amount > 0.004) {
            $db->execute(
                'INSERT INTO retailer_due_collections (trip_id, retailer_id, amount, note) VALUES (?, ?, ?, ?)',
                [$tripId, $retailerId, round($amount, 2), 'Collected with delivery']
            );
        }
    }

    // ----------------------------------------------------------------- stops

    /** @return list<array<string, mixed>> one stop per retailer, all of its trip orders grouped by company */
    public static function stops(array $trip): array
    {
        $db = self::db();
        $orders = $db->fetchAll(
            "SELECT o.*, c.name AS company, s.name AS sr_name,
                    r.name AS retailer_name, r.phone AS retailer_phone, r.address, r.lat, r.lng
             FROM orders o
             JOIN companies c ON c.id = o.company_id
             LEFT JOIN salesmen s ON s.id = o.sr_id
             LEFT JOIN retailers r ON r.id = o.retailer_id
             WHERE o.trip_id = ?
             ORDER BY o.is_ready_sale, o.id",
            [$trip['id']]
        );
        if ($orders === []) {
            return [];
        }

        $ids = implode(',', array_map(static fn(array $o): int => (int) $o['id'], $orders));
        $items = [];
        foreach ($db->fetchAll(
            "SELECT oi.*, COALESCE(oi.product_name, p.name) AS name, COALESCE(oi.unit_type, p.unit_type) AS unit_type, p.qty_per_unit FROM order_items oi JOIN products p ON p.id = oi.product_id
             WHERE oi.order_id IN ({$ids}) ORDER BY oi.id"
        ) as $it) {
            $items[(int) $it['order_id']][] = $it;
        }
        $damages = [];
        foreach ($db->fetchAll(
            "SELECT d.*, p.name FROM delivery_damages d JOIN products p ON p.id = d.product_id WHERE d.trip_id = ? ORDER BY d.id",
            [$trip['id']]
        ) as $d) {
            $damages[(int) $d['retailer_id']][] = [
                'order_id' => (int) $d['order_id'],
                'product_id' => (int) $d['product_id'],
                'name' => $d['name'],
                'pcs' => (int) $d['qty_pcs'],
                'amount' => (float) $d['amount'],
            ];
        }
        $collected = [];
        foreach ($db->fetchAll('SELECT retailer_id, SUM(amount) AS amt FROM retailer_due_collections WHERE trip_id = ? GROUP BY retailer_id', [$trip['id']]) as $c) {
            $collected[(int) $c['retailer_id']] = (float) $c['amt'];
        }
        $van = self::vanStock($trip['id']);
        // What the shops still waiting ordered in all: more than the van holds = somebody will get less
        $need = [];
        foreach ($orders as $o) {
            if (in_array($o['status'], ['assigned', 'pending'], true)) {
                foreach ($items[(int) $o['id']] ?? [] as $it) {
                    $need[(int) $it['product_id']] = ($need[(int) $it['product_id']] ?? 0) + (int) $it['ordered_pcs'];
                }
            }
        }
        $credits = self::shopCredits($trip);
        $requests = DueRequest::forTrip((int) $trip['id']);

        $stops = [];
        foreach ($orders as $o) {
            $rid = (int) $o['retailer_id'];
            if (!isset($stops[$rid])) {
                $stops[$rid] = [
                    'id' => (string) $rid,
                    'retailer_name' => $o['retailer_name'] ?? $o['retailer_name_snapshot'],
                    'phone' => $o['retailer_phone'] ? Phone::format($o['retailer_phone']) : '',
                    'address' => (string) ($o['address'] ?? ''),
                    'lat' => (float) ($o['lat'] ?? 0),
                    'lng' => (float) ($o['lng'] ?? 0),
                    'sr_names' => [],
                    'companies' => [],
                    'damages' => $damages[$rid] ?? [],
                    'old_due_collected' => round($collected[$rid] ?? 0.0, 2),
                    'existing_due' => 0.0,
                    // earlier damage / cash above a bill: comes off this bill
                    'credit' => $credits[$rid] ?? 0.0,
                    // cash taken above this trip's bill (after the damage was changed)
                    'advance' => self::tripCredit((int) $trip['id'], $rid)['advance'],
                    'paid_amount' => 0.0,
                    // the memos' part of paid_amount, without the shop's ready sales
                    'order_paid' => 0.0,
                    'due_amount' => 0.0,
                    'cancel_reason' => '',
                    'loaded_at' => $trip['dispatched_at'] ?? null,
                    'due_request' => $requests[$rid] ?? null,
                ];
            }
            $st = &$stops[$rid];
            $resolved = !in_array($o['status'], ['assigned', 'pending'], true);
            if ($o['sr_name'] && !in_array($o['sr_name'], $st['sr_names'], true)) {
                $st['sr_names'][] = $o['sr_name'];
            }
            $st['companies'][] = [
                'id' => (string) $o['id'],
                'order_code' => $o['order_code'],
                'name' => $o['company'],
                'company_id' => (int) $o['company_id'],
                'sr' => $o['sr_name'] ?? 'Ready Sale',
                'ready_sale' => (bool) $o['is_ready_sale'],
                'status_key' => $o['status'],
                'cancelled' => $o['status'] === 'cancelled',
                'cancel_reason' => $o['cancel_reason'],
                'ordered_at' => $o['created_at'],
                'delivered_at' => $o['delivered_at'],
                'items' => array_map(static function (array $it) use ($resolved, $van, $need): array {
                    $pid = (int) $it['product_id'];
                    $stock = ($van[$pid]['available_pcs'] ?? 0) + ($resolved ? (int) $it['delivered_pcs'] : 0);
                    // Not delivered yet: start from the ordered qty, but never more than the van holds
                    $qty = $resolved ? (int) $it['delivered_pcs'] : min((int) $it['ordered_pcs'], max(0, $stock));

                    return [
                        'product_id' => (string) $pid,
                        'name' => $it['name'],
                        'unit_type' => $it['unit_type'],
                        'qty_per_unit' => (int) $it['qty_per_unit'],
                        'ordered_qty' => (int) $it['ordered_pcs'],
                        'qty' => $qty,
                        'base_rate' => (float) $it['base_rate_pc'],
                        'sr_rate' => (float) $it['sr_rate_pc'],
                        // pieces left in the van that this line could still take
                        'stock' => $stock,
                        // pieces all waiting shops ordered together, only when the van does not hold that many
                        'van_need' => !$resolved && ($need[$pid] ?? 0) > max(0, $stock) ? $need[$pid] : 0,
                    ];
                }, $items[(int) $o['id']] ?? []),
            ];
            $st['paid_amount'] = round($st['paid_amount'] + (float) $o['paid_amount'], 2);
            if (!$o['is_ready_sale']) {
                $st['order_paid'] = round($st['order_paid'] + (float) $o['paid_amount'], 2);
            }
            $st['due_amount'] = round($st['due_amount'] + (float) $o['due_amount'], 2);
            if ($o['status'] === 'cancelled' && $o['cancel_reason']) {
                $st['cancel_reason'] = $o['cancel_reason'];
            }
            unset($st);
        }

        foreach ($stops as &$st) {
            $keys = array_column($st['companies'], 'status_key');
            $st['status'] = match (true) {
                in_array('assigned', $keys, true) || in_array('pending', $keys, true) => 'Pending',
                count(array_filter($keys, static fn(string $k): bool => $k !== 'cancelled')) === 0 => 'Cancelled',
                $st['due_amount'] > 0.004 => 'Due',
                default => 'Delivered',
            };
            $st['van_short'] = array_sum(array_merge(...array_map(static fn(array $c): array => array_column($c['items'], 'van_need'), $st['companies']))) > 0;
            $st['editable'] = $trip['editable'] && count(array_filter($st['companies'], static fn(array $c): bool => !$c['ready_sale'])) > 0;
        }
        unset($st);

        return array_values($stops);
    }

    /**
     * Saves a retailer stop: delivered pieces per order line, cancelled orders, damage returns and the payment.
     *
     * @param array{orders:list<array{id:int, cancelled:bool, items:list<array{product_id:int, pcs:int}>}>, damages:list<array{order_id:int, product_id:int, pcs:int}>, paid:float, cancel_reason:?string, use_credit?:bool} $d
     */
    public static function saveStop(array $dsr, int $retailerId, array $d): void
    {
        $trip = self::editableTrip($dsr['id']);
        $db = self::db();

        $orders = [];
        foreach ($db->fetchAll(
            'SELECT * FROM orders WHERE trip_id = ? AND retailer_id = ? AND is_ready_sale = 0',
            [$trip['id'], $retailerId]
        ) as $o) {
            $orders[(int) $o['id']] = $o;
        }
        if ($orders === []) {
            throw new HttpError('This retailer has no orders on your trip.', 404);
        }

        $input = [];
        foreach ($d['orders'] as $o) {
            if (!isset($orders[$o['id']])) {
                throw new HttpError('An order does not belong to this stop. Reload and try again.', 422);
            }
            $input[$o['id']] = $o;
        }
        if (count($input) !== count($orders)) {
            throw new HttpError('Every order of this retailer must be included. Reload and try again.', 422);
        }

        $reason = trim((string) ($d['cancel_reason'] ?? ''));
        $van = self::vanStock($trip['id']);
        $lines = [];
        $usedPcs = [];
        foreach ($input as $oid => $o) {
            $orderItems = [];
            foreach ($db->fetchAll('SELECT * FROM order_items WHERE order_id = ?', [$oid]) as $it) {
                $orderItems[(int) $it['product_id']] = $it;
            }
            if ($o['cancelled']) {
                if ($reason === '') {
                    throw new HttpError('Select a reason for the cancelled order(s).', 422);
                }
                continue;
            }
            foreach ($o['items'] as $it) {
                $row = $orderItems[$it['product_id']] ?? null;
                if ($row === null) {
                    throw new HttpError('A product is not part of the order. Use Ready Sale for extra products.', 422);
                }
                if ($it['pcs'] < 0) {
                    throw new HttpError('Quantity cannot be negative.', 422);
                }
                $lines[$oid][$it['product_id']] = $it['pcs'];
                $usedPcs[$it['product_id']] = ($usedPcs[$it['product_id']] ?? 0) + $it['pcs'];
            }
        }

        // Van availability: what other orders on the trip have not taken (this stop's old values are freed)
        foreach ($usedPcs as $pid => $pcs) {
            $own = 0;
            foreach ($orders as $oid => $o) {
                $own += (int) ($db->fetch('SELECT delivered_pcs FROM order_items WHERE order_id = ? AND product_id = ?', [$oid, $pid])['delivered_pcs'] ?? 0);
            }
            $free = ($van[$pid]['available_pcs'] ?? 0) + $own;
            if ($pcs > $free) {
                $name = $van[$pid]['name'] ?? 'A product';
                throw new HttpError("{$name}: only {$free} pcs left in the van.", 422);
            }
        }

        // Damage returns: accept any product from the trip's assigned SRs/partner; link to matching company order when bill covers it, else trip-level (order_id = NULL)
        $orderByCompany = [];
        foreach ($input as $oid => $o) {
            if (!$o['cancelled']) {
                $orderByCompany[(int) $orders[$oid]['company_id']] = (int) $oid;
            }
        }
        $damages = [];
        foreach ($d['damages'] as $dm) {
            if (($dm['pcs'] ?? 0) < 1) {
                throw new HttpError('ড্যামেজ পিসের সংখ্যা কমপক্ষে ১ হতে হবে।', 422);
            }
            $p = $db->fetch(
                'SELECT id, company_id, name, COALESCE(NULLIF(base_price, 0), company_price, 0) AS rate FROM products WHERE id = ? AND partner_id = ? AND deleted_at IS NULL',
                [$dm['product_id'], $trip['partner_id']]
            );
            if ($p === null) {
                throw new HttpError('ড্যামেজ পণ্যটি খুঁজে পাওয়া যায়নি।', 422);
            }
            $cid = (int) $p['company_id'];
            $linkedOid = null;
            if (!empty($dm['order_id']) && isset($orders[$dm['order_id']]) && empty($input[$dm['order_id']]['cancelled']) && (int) $orders[$dm['order_id']]['company_id'] === $cid) {
                $linkedOid = (int) $dm['order_id'];
            } elseif (isset($orderByCompany[$cid])) {
                $linkedOid = $orderByCompany[$cid];
            }
            $damages[] = [
                'order_id' => $linkedOid,
                'product_id' => (int) $p['id'],
                'pcs' => (int) $dm['pcs'],
                'amount' => round((int) $dm['pcs'] * (float) $p['rate'], 2),
                'company_id' => $cid,
            ];
        }

        $base = [];
        $srTotals = [];
        foreach ($input as $oid => $o) {
            if ($o['cancelled']) {
                continue;
            }
            $base[$oid] = 0.0;
            $sr = 0.0;
            foreach ($db->fetchAll('SELECT * FROM order_items WHERE order_id = ?', [$oid]) as $it) {
                $pcs = $lines[$oid][(int) $it['product_id']] ?? 0;
                $base[$oid] += $pcs * (float) $it['base_rate_pc'];
                $sr += $pcs * (float) $it['sr_rate_pc'];
            }
            $srTotals[$oid] = round($sr, 2);
        }
        // An app that does not know about credit shows another bill, so credit is used only when asked for
        $credit = !empty($d['use_credit']) ? (self::shopCredits($trip, $retailerId)[$retailerId] ?? 0.0) : 0.0;
        $plan = self::bills($srTotals, $damages, $credit);
        $bills = $plan['bills'];
        $shouldPay = $plan['should_pay'];
        $oldDue = self::collectableDue($trip, $retailerId);
        $advance = self::tripCredit((int) $trip['id'], $retailerId)['advance'];
        $paid = round($d['paid'], 2);
        if ($paid < 0 || $paid - ($shouldPay + $oldDue + $advance) > 0.004) {
            throw new HttpError('সর্বোচ্চ ৳ ' . number_format($shouldPay + $oldDue + $advance, 2) . ' নেওয়া যাবে (আজকের বিল ৳ ' . number_format($shouldPay, 2) . ', আগের বাকি ৳ ' . number_format($oldDue, 2) . ')।', 422);
        }
        $left = min($paid, $shouldPay);
        $collect = round(min($paid - $left, $oldDue), 2);
        $credits = ['damage' => $plan['surplus'], 'advance' => round($paid - $left - $collect, 2), 'use' => $plan['credit_used']];

        $db->transaction(static function (Database $db) use ($trip, $retailerId, $orders, $input, $lines, $base, $srTotals, $bills, $damages, $left, $collect, $credits, $usedPcs, $reason): void {
            self::lockTrip($db, (int) $trip['id']);
            foreach ($input as $oid => $o) {
                $order = $orders[$oid];
                if ($o['cancelled']) {
                    $db->execute(
                        "UPDATE orders SET status = 'cancelled', cancel_reason = ?, delivered_base_total = 0, delivered_sr_total = 0, delivery_oc = 0,
                            damage_amount = 0, paid_amount = 0, due_amount = 0, platform_fee_amount = 0, delivered_at = NOW() WHERE id = ?",
                        [mb_substr('DSR: ' . $reason, 0, 255), $oid]
                    );
                    $db->execute('UPDATE order_items SET delivered_pcs = 0, delivery_oc = 0 WHERE order_id = ?', [$oid]);
                    continue;
                }

                foreach ($db->fetchAll('SELECT * FROM order_items WHERE order_id = ?', [$oid]) as $it) {
                    $pcs = $lines[$oid][(int) $it['product_id']] ?? 0;
                    $db->execute(
                        'UPDATE order_items SET delivered_pcs = ?, delivery_oc = ? WHERE id = ?',
                        [$pcs, round($pcs * ((float) $it['sr_rate_pc'] - (float) $it['base_rate_pc']), 2), $it['id']]
                    );
                }

                $b = $bills[$oid] + ['base' => round($base[$oid], 2), 'sr' => $srTotals[$oid]];
                $pay = round(min($left, $b['bill']), 2);
                $left = round($left - $pay, 2);
                $due = round($b['bill'] - $pay, 2);
                $status = $due <= 0.004 ? 'delivered' : ($pay > 0 ? 'partial' : 'due');
                $fee = PlatformFee::amount($b['base'], (float) ($order['platform_fee_rate'] ?? 0));
                $db->execute(
                    'UPDATE orders SET status = ?, cancel_reason = NULL, delivered_base_total = ?, delivered_sr_total = ?, delivery_oc = ?,
                        damage_amount = ?, paid_amount = ?, due_amount = ?, platform_fee_amount = ?, delivered_at = NOW() WHERE id = ?',
                    [$status, $b['base'], $b['sr'], round($b['sr'] - $b['base'], 2), $b['damage'], $pay, max(0, $due), $fee, $oid]
                );
            }

            self::writeDamages($db, (int) $trip['id'], $retailerId, $damages);
            self::writeOldDue($db, (int) $trip['id'], $retailerId, $collect);
            self::saveCredit($db, $trip, $retailerId, $credits);
            self::syncVan($db, $trip['id']);
            self::checkVan($db, (int) $trip['id'], array_keys($usedPcs));
            // due left at the shop → partner must approve it
            DueRequest::sync($db, $trip, $retailerId);
        });
    }

    /** Undo: puts the stop's orders back to "not delivered yet". */
    public static function resetStop(array $dsr, int $retailerId): void
    {
        $trip = self::editableTrip($dsr['id']);
        self::db()->transaction(static function (Database $db) use ($trip, $retailerId): void {
            $ids = array_column($db->fetchAll(
                'SELECT id FROM orders WHERE trip_id = ? AND retailer_id = ? AND is_ready_sale = 0',
                [$trip['id'], $retailerId]
            ), 'id');
            if ($ids === []) {
                throw new HttpError('This retailer has no orders on your trip.', 404);
            }
            $in = implode(',', array_map('intval', $ids));
            $db->execute(
                "UPDATE orders SET status = 'assigned', cancel_reason = NULL, delivered_base_total = 0, delivered_sr_total = 0, delivery_oc = 0,
                    damage_amount = 0, paid_amount = 0, due_amount = 0, platform_fee_amount = 0, delivered_at = NULL WHERE id IN ({$in})"
            );
            $db->execute("UPDATE order_items SET delivered_pcs = 0, delivery_oc = 0 WHERE order_id IN ({$in})");
            $db->execute('DELETE FROM delivery_damages WHERE trip_id = ? AND retailer_id = ?', [$trip['id'], $retailerId]);
            $db->execute('DELETE FROM retailer_due_collections WHERE trip_id = ? AND retailer_id = ?', [$trip['id'], $retailerId]);
            self::saveCredit($db, $trip, $retailerId, []);
            self::syncVan($db, $trip['id']);
            DueRequest::forget($db, (int) $trip['id'], $retailerId);
        });
    }

    /**
     * Partner refused the due: every order of the shop is cancelled (goods count back into the van, money taken for
     * them goes back to the shop). An old due the DSR collected at that shop stays collected.
     */
    public static function cancelStopForDue(Database $db, int $tripId, int $retailerId, string $note): void
    {
        $ids = array_column($db->fetchAll('SELECT id FROM orders WHERE trip_id = ? AND retailer_id = ? AND is_ready_sale = 0', [$tripId, $retailerId]), 'id');
        if ($ids === []) {
            throw new HttpError('এই দোকানের কোনো অর্ডার এই ট্রিপে নেই।', 404);
        }
        $in = implode(',', array_map('intval', $ids));
        $reason = 'বাকি অনুমোদন হয়নি — মাল ফেরত' . ($note !== '' ? ' (' . $note . ')' : '');
        $db->execute(
            "UPDATE orders SET status = 'cancelled', cancel_reason = ?, delivered_base_total = 0, delivered_sr_total = 0, delivery_oc = 0,
                damage_amount = 0, paid_amount = 0, due_amount = 0, platform_fee_amount = 0 WHERE id IN ({$in})",
            [mb_substr($reason, 0, 255)]
        );
        $db->execute("UPDATE order_items SET delivered_pcs = 0, delivery_oc = 0 WHERE order_id IN ({$in})");
        $db->execute("DELETE FROM due_approvals WHERE order_id IN ({$in})");
        $db->execute('DELETE FROM delivery_damages WHERE trip_id = ? AND retailer_id = ?', [$tripId, $retailerId]);
        $db->execute('DELETE FROM shop_credits WHERE trip_id = ? AND retailer_id = ?', [$tripId, $retailerId]);
        self::syncVan($db, $tripId);
    }

    // ------------------------------------------------------------ ready sale

    /** @return list<array<string, mixed>> partner retailers for the Ready Sale picker */
    public static function retailers(int $partnerId, array $prioritySrIds = [], ?float $lat = null, ?float $lng = null, ?int $limit = null): array
    {
        $list = Retailer::forSrMap($partnerId, $lat, $lng, $limit);
        $byId = [];
        foreach ($list as $r) {
            $id = (string) $r['id'];
            $byId[$id] = ['id' => $id] + $r;
        }

        $srIds = array_values(array_filter(array_map('intval', $prioritySrIds), static fn(int $v): bool => $v > 0));
        if ($limit !== null && $srIds !== []) {
            $in = implode(',', $srIds);
            $srRows = self::db()->fetchAll(
                "SELECT id, partner_id, created_by_sr_id, name, phone, address, lat, lng, due_balance
                 FROM retailers
                 WHERE status = 'active' AND created_by_sr_id IN ({$in})
                 ORDER BY id DESC"
            );
            foreach ($srRows as $r) {
                $id = (string) $r['id'];
                if (!isset($byId[$id])) {
                    $byId[$id] = [
                        'id' => $id,
                        'name' => $r['name'],
                        'phone' => $r['phone'] ? Phone::format($r['phone']) : '',
                        'address' => $r['address'],
                        'lat' => (float) $r['lat'],
                        'lng' => (float) $r['lng'],
                        'sr_id' => isset($r['created_by_sr_id']) ? (int) $r['created_by_sr_id'] : null,
                        'due' => (float) $r['due_balance'],
                    ];
                }
            }
        }

        // Shops are global; the DSR sees only what the shop owes his own partner
        $due = Due::shopBalances($partnerId);

        return array_values(array_map(static fn(array $r): array => ['due' => $due[(int) $r['id']] ?? 0.0] + $r, $byId));
    }

    /**
     * Sells one or multiple van stock products at dealer price (cash). Supports multi-company cart cleanly.
     *
     * @param array{
     *     retailer_id:?int,
     *     new_retailer:?array{name:string, phone:?string, address:string, lat:float, lng:float},
     *     items?:list<array{product_id:int, pcs:int}>,
     *     product_id?:int,
     *     pcs?:int
     * } $d
     */
    public static function readySale(array $dsr, array $d): array
    {
        $trip = self::editableTrip($dsr['id']);
        $van = self::vanStock($trip['id']);

        $rawItems = !empty($d['items']) && is_array($d['items'])
            ? $d['items']
            : [['product_id' => (int) ($d['product_id'] ?? 0), 'pcs' => (int) ($d['pcs'] ?? 0)]];

        $merged = [];
        foreach ($rawItems as $it) {
            $pid = (int) ($it['product_id'] ?? 0);
            $pcs = (int) ($it['pcs'] ?? 0);
            if ($pid < 1 || $pcs < 1) {
                continue;
            }
            $merged[$pid] = ($merged[$pid] ?? 0) + $pcs;
        }
        if ($merged === []) {
            throw new HttpError('ভ্যান থেকে অন্তত ১টি পণ্য ও পরিমাণ নির্বাচন করুন।', 422);
        }

        $byCompany = [];
        foreach ($merged as $pid => $pcs) {
            $p = $van[$pid] ?? null;
            if ($p === null) {
                throw new HttpError('ভ্যানে লোড করা পণ্য থেকে নির্বাচন করুন।', 422);
            }
            if ($pcs > $p['available_pcs']) {
                throw new HttpError("{$p['name']}: ভ্যানে মাত্র {$p['available_pcs']} পিস বাকি আছে।", 422);
            }
            $byCompany[(int) $p['company_id']][] = ['product' => $p, 'pcs' => $pcs];
        }

        return self::db()->transaction(static function (Database $db) use ($dsr, $trip, $d, $byCompany): array {
            self::lockTrip($db, (int) $trip['id']);
            if ($d['new_retailer'] !== null) {
                $r = $d['new_retailer'];
                if ($r['lat'] == 0.0 && $r['lng'] == 0.0) {
                    throw new HttpError('দোকানের অবস্থান পাওয়া যায়নি। লোকেশন অ্যাক্সেস চালু করুন।', 422);
                }
                $db->execute(
                    'INSERT INTO retailers (partner_id, name, phone, address, lat, lng) VALUES (NULL, ?, ?, ?, ?, ?)',
                    [$r['name'], $r['phone'], $r['address'], $r['lat'], $r['lng']]
                );
                $retailerId = (int) $db->lastInsertId();
            } else {
                $retailerId = (int) $d['retailer_id'];
            }
            $retailer = Retailer::findForPartner($trip['partner_id'], $retailerId);

            $grandTotal = 0.0;
            $createdOrders = [];
            $receiptItems = [];

            foreach ($byCompany as $companyId => $lines) {
                $companyTotal = 0.0;
                foreach ($lines as $line) {
                    $companyTotal += $line['pcs'] * (float) $line['product']['base_rate'];
                }
                $companyTotal = round($companyTotal, 2);
                $rate = PlatformFee::rateAt($trip['partner_id'], $companyId);

                $db->execute(
                    "INSERT INTO orders (order_code, partner_id, company_id, sr_id, retailer_id, retailer_name_snapshot, trip_id, order_date, is_ready_sale,
                        order_base_total, order_sr_total, order_oc, delivered_base_total, delivered_sr_total, delivery_oc, paid_amount, due_amount,
                        platform_fee_rate, platform_fee_amount, status, notes, delivered_at)
                     VALUES (?, ?, ?, NULL, ?, ?, ?, ?, 1, ?, ?, 0, ?, ?, 0, ?, 0, ?, ?, 'delivered', ?, NOW())",
                    [
                        'TMP-' . bin2hex(random_bytes(8)),
                        $trip['partner_id'],
                        $companyId,
                        $retailerId,
                        $retailer['name'],
                        $trip['id'],
                        $trip['date'],
                        $companyTotal,
                        $companyTotal,
                        $companyTotal,
                        $companyTotal,
                        $companyTotal,
                        $rate,
                        PlatformFee::amount($companyTotal, $rate),
                        'Ready sale by DSR ' . $dsr['name'],
                    ]
                );
                $oid = (int) $db->lastInsertId();
                $code = 'RS-' . date('ymd', strtotime($trip['date'])) . '-' . str_pad((string) $oid, 5, '0', STR_PAD_LEFT);
                $db->execute('UPDATE orders SET order_code = ? WHERE id = ?', [$code, $oid]);

                foreach ($lines as $line) {
                    $p = $line['product'];
                    $pcs = $line['pcs'];
                    $db->execute(
                        'INSERT INTO order_items (order_id, product_id, ordered_pcs, delivered_pcs, base_rate_pc, sr_rate_pc, mrp_pc, product_name, unit_type)
                         VALUES (?, ?, ?, ?, ?, ?, (SELECT mrp FROM products WHERE id = ?), (SELECT name FROM products WHERE id = ?), (SELECT unit_type FROM products WHERE id = ?))',
                        [$oid, $p['id'], $pcs, $pcs, $p['base_rate'], $p['base_rate'], $p['id'], $p['id'], $p['id']]
                    );
                    $receiptItems[] = [
                        'name' => $p['name'],
                        'pcs' => $pcs,
                        'rate' => $p['base_rate'],
                        'total' => round($pcs * (float) $p['base_rate'], 2),
                    ];
                }

                $grandTotal = round($grandTotal + $companyTotal, 2);
                $createdOrders[] = ['id' => $oid, 'code' => $code, 'total' => $companyTotal];
            }

            self::syncVan($db, $trip['id']);
            self::checkVan($db, (int) $trip['id'], array_map('intval', array_column(array_column(array_merge(...array_values($byCompany)), 'product'), 'id')));

            return [
                'retailer' => $retailer['name'],
                'retailer_id' => $retailerId,
                'total' => $grandTotal,
                'order_id' => $createdOrders[0]['id'] ?? 0,
                'codes' => array_column($createdOrders, 'code'),
                'items' => $receiptItems,
                'new_retailer' => $d['new_retailer'] !== null ? [
                    'id' => (string) $retailer['id'],
                    'name' => $retailer['name'],
                    'phone' => $retailer['phone'] ? Phone::format($retailer['phone']) : '',
                    'address' => $retailer['address'],
                    'lat' => (float) $retailer['lat'],
                    'lng' => (float) $retailer['lng'],
                    'sr_id' => isset($retailer['created_by_sr_id']) ? (int) $retailer['created_by_sr_id'] : null,
                    'due' => (float) $retailer['due_balance'],
                ] : null,
            ];
        });
    }

    public static function deleteReadySale(array $dsr, int $orderId): void
    {
        $trip = self::editableTrip($dsr['id']);
        self::db()->transaction(static function (Database $db) use ($trip, $orderId): void {
            $where = 'id = ? AND trip_id = ? AND is_ready_sale = 1';
            $db->archiveDelete('order_items', "order_id IN (SELECT id FROM orders WHERE {$where})", [$orderId, $trip['id']]);
            $n = $db->archiveDelete('orders', $where, [$orderId, $trip['id']]);
            if ($n === 0) {
                throw new HttpError('Ready sale not found.', 404);
            }
            self::syncVan($db, $trip['id']);
        });
    }

    /**
     * Partner removes a ready sale the DSR made by mistake, while the trip is not approved yet.
     * The goods go back to the van. A trip already submitted for review is sent back to the DSR,
     * so the settlement is counted again without this sale.
     */
    public static function partnerDeleteReadySale(int $partnerId, int $orderId): array
    {
        return self::db()->transaction(static function (Database $db) use ($partnerId, $orderId): array {
            $o = $db->fetch(
                'SELECT o.id, o.order_code, o.trip_id, t.status AS trip_status FROM orders o JOIN trips t ON t.id = o.trip_id
                 WHERE o.id = ? AND o.partner_id = ? AND o.is_ready_sale = 1 AND o.ready_sale_id IS NULL FOR UPDATE',
                [$orderId, $partnerId]
            );
            if ($o === null) {
                throw new HttpError('Ready Sale পাওয়া যায়নি।', 404);
            }
            if (!in_array($o['trip_status'], ['dispatched', 'in_review'], true)) {
                throw new HttpError('এই ট্রিপের হিসাব approve হয়ে গেছে, তাই Ready Sale মোছা যাবে না।', 422);
            }
            $db->archiveDelete('order_items', 'order_id = ?', [$orderId]);
            $db->archiveDelete('orders', 'id = ?', [$orderId]);
            self::syncVan($db, (int) $o['trip_id']);
            $sentBack = $o['trip_status'] === 'in_review';
            if ($sentBack) {
                $db->execute("UPDATE trip_settlements SET status = 'returned', review_note = ? WHERE trip_id = ?",
                    ["পার্টনার ভুল Ready Sale {$o['order_code']} মুছেছেন। হিসাব আবার জমা দিন।", $o['trip_id']]);
                $db->execute("UPDATE trips SET status = 'dispatched' WHERE id = ?", [$o['trip_id']]);
            }

            return $o + ['sent_back' => $sentBack];
        });
    }

    /** @return list<array<string, mixed>> all products of the trip's assigned SRs' companies (not limited to van stock) */
    public static function damageProducts(int $partnerId, array $srIds = []): array
    {
        $srList = array_values(array_filter(array_map('intval', $srIds), static fn(int $v): bool => $v > 0));
        $companyFilterSql = '';
        if ($srList !== []) {
            $in = implode(',', $srList);
            $compIds = array_values(array_unique(array_filter(array_map('intval', array_column(
                self::db()->fetchAll("SELECT DISTINCT company_id FROM salesmen WHERE id IN ({$in}) AND partner_id = ? AND deleted_at IS NULL", [$partnerId]),
                'company_id'
            )))));
            if ($compIds !== []) {
                $companyFilterSql = ' AND p.company_id IN (' . implode(',', $compIds) . ')';
            }
        }

        return array_map(static fn(array $r): array => Product::visual((int) $r['id'], (string) $r['name'], $r['image_path']) + [
            'id' => (string) $r['id'],
            'name' => $r['name'],
            'company_id' => (int) $r['company_id'],
            'company' => $r['company'],
            'unit_type' => $r['unit_type'],
            'qty_per_unit' => (int) $r['qty_per_unit'],
            'rate' => (float) $r['rate'],
        ], self::db()->fetchAll(
            "SELECT p.id, p.name, p.company_id, c.name AS company,
                    COALESCE(NULLIF(p.base_price, 0), p.company_price, 0) AS rate,
                    p.unit_type, p.qty_per_unit, p.image_path
             FROM products p
             JOIN companies c ON c.id = p.company_id
             WHERE p.partner_id = ? AND p.deleted_at IS NULL AND p.status = 'active'{$companyFilterSql}
             ORDER BY c.name, p.name",
            [$partnerId]
        ));
    }

    /**
     * Direct damage submission for a retailer on the editable trip (supports any assigned SR product, even if not on van or not ordered).
     *
     * @param list<array{product_id:int, pcs:int}> $items
     * @return array{count:int, total:float, retailer:string}
     */
    public static function saveDamages(array $dsr, int $retailerId, array $items): array
    {
        $trip = self::editableTrip($dsr['id']);
        $retailer = Retailer::findForPartner($trip['partner_id'], $retailerId);

        $merged = [];
        foreach ($items as $it) {
            $pid = (int) ($it['product_id'] ?? 0);
            $pcs = (int) ($it['pcs'] ?? 0);
            if ($pid < 1 || $pcs < 1) {
                continue;
            }
            $merged[$pid] = ($merged[$pid] ?? 0) + $pcs;
        }

        $allowed = [];
        foreach (self::damageProducts($trip['partner_id'], $trip['sr_ids'] ?? []) as $ap) {
            $allowed[(int) $ap['id']] = $ap;
        }

        $totalAmt = 0.0;
        $clean = [];
        foreach ($merged as $pid => $pcs) {
            $p = $allowed[$pid] ?? null;
            if ($p === null) {
                throw new HttpError('নির্বাচিত পণ্যটি এই ট্রিপের SR-এর তালিকায় নেই।', 422);
            }
            $amt = round($pcs * (float) $p['rate'], 2);
            $totalAmt = round($totalAmt + $amt, 2);
            $clean[] = [
                'product_id' => $pid,
                'company_id' => (int) $p['company_id'],
                'pcs' => $pcs,
                'amount' => $amt,
            ];
        }

        self::db()->transaction(static function (Database $db) use ($trip, $retailerId, $clean): void {
            self::lockTrip($db, (int) $trip['id']);
            $orders = [];
            $byCompany = [];
            $waiting = false;
            foreach ($db->fetchAll(
                "SELECT * FROM orders WHERE trip_id = ? AND retailer_id = ? AND is_ready_sale = 0 AND status <> 'cancelled' ORDER BY id",
                [$trip['id'], $retailerId]
            ) as $o) {
                $orders[(int) $o['id']] = $o;
                $byCompany[(int) $o['company_id']] ??= (int) $o['id'];
                $waiting = $waiting || in_array($o['status'], ['assigned', 'pending'], true);
            }
            $damages = array_map(static fn(array $dm): array => $dm + ['order_id' => $byCompany[$dm['company_id']] ?? null], $clean);

            if ($waiting) {
                // Not delivered yet: the bill is worked out when the stop is saved
                self::writeDamages($db, (int) $trip['id'], $retailerId, $damages);
                return;
            }

            // Already delivered: same cash in hand, new bill. Extra cash clears the old due, the rest is the shop's
            // credit; a smaller damage leaves a due that needs the partner's approval.
            $had = self::tripCredit((int) $trip['id'], $retailerId);
            $old = (float) $db->fetch('SELECT COALESCE(SUM(amount), 0) AS a FROM retailer_due_collections WHERE trip_id = ? AND retailer_id = ?', [$trip['id'], $retailerId])['a'];
            $cash = round(array_sum(array_map(static fn(array $o): float => (float) $o['paid_amount'], $orders)) + $old + $had['advance'], 2);
            $plan = self::bills(array_map(static fn(array $o): float => (float) $o['delivered_sr_total'], $orders), $damages, $had['use']);
            $left = min($cash, $plan['should_pay']);
            $extra = round($cash - $left, 2);
            $collect = round(min($extra, self::collectableDue($trip, $retailerId)), 2);
            foreach ($plan['bills'] as $oid => $b) {
                $pay = round(min($left, $b['bill']), 2);
                $left = round($left - $pay, 2);
                $due = round($b['bill'] - $pay, 2);
                $db->execute(
                    'UPDATE orders SET status = ?, damage_amount = ?, paid_amount = ?, due_amount = ? WHERE id = ?',
                    [$due <= 0.004 ? 'delivered' : ($pay > 0 ? 'partial' : 'due'), $b['damage'], $pay, max(0, $due), $oid]
                );
            }
            self::writeDamages($db, (int) $trip['id'], $retailerId, $damages);
            self::writeOldDue($db, (int) $trip['id'], $retailerId, $collect);
            self::saveCredit($db, $trip, $retailerId, ['damage' => $plan['surplus'], 'advance' => round($extra - $collect, 2), 'use' => $plan['credit_used']]);
            DueRequest::sync($db, $trip, $retailerId);
        });

        return ['count' => count($clean), 'total' => $totalAmt, 'retailer' => $retailer['name']];
    }

    // -------------------------------------------------------------- expenses

    /** @return list<array<string, mixed>> */
    public static function expenses(int $tripId): array
    {
        return array_map(static fn(array $e): array => [
            'id' => (int) $e['id'],
            'title' => $e['title'],
            'category' => $e['category'],
            'amount' => (float) $e['amount'],
            'note' => $e['note'],
            'time' => date('h:i A', strtotime((string) $e['expense_at'])),
            'date' => date('Y-m-d', strtotime((string) $e['expense_at'])),
        ], self::db()->fetchAll('SELECT * FROM trip_expenses WHERE trip_id = ? ORDER BY expense_at DESC, id DESC', [$tripId]));
    }

    /** @param array{title:string, category:string, amount:float, note:?string} $d */
    public static function addExpense(array $dsr, array $d): void
    {
        $trip = self::editableTrip($dsr['id']);
        if (!in_array($d['category'], self::EXPENSE_CATEGORIES, true)) {
            throw new HttpError('Select a valid category.', 422);
        }
        if ($d['amount'] <= 0 || $d['amount'] > 1000000) {
            throw new HttpError('Enter a valid amount.', 422);
        }
        self::db()->execute(
            'INSERT INTO trip_expenses (trip_id, dsr_id, title, category, amount, note) VALUES (?, ?, ?, ?, ?, ?)',
            [$trip['id'], $dsr['id'], $d['title'], $d['category'], round($d['amount'], 2), $d['note']]
        );
    }

    public static function deleteExpense(array $dsr, int $id): void
    {
        $trip = self::editableTrip($dsr['id']);
        if (self::db()->archiveDelete('trip_expenses', 'id = ? AND trip_id = ?', [$id, $trip['id']]) === 0) {
            throw new HttpError('Expense not found.', 404);
        }
    }
}
