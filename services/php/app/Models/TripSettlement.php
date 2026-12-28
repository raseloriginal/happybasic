<?php

declare(strict_types=1);

namespace App\Models;

use App\Support\Format;
use App\Support\HttpError;
use App\Support\Phone;
use Core\Database;

/**
 * Trip cash settlement.
 *   System Cash = delivered (SR price) + ready sale + old due collected + advance − damage − credit used − new due
 *   (damage = only what came off today's bills; damage above the bill is the shop's credit, see shop_credits)
 *   Net Pay     = System Cash − expenses
 * DSR submits (trip → in_review); partner verifies cash, returned stock & damage then approves (trip → settled)
 * or sends it back (trip → dispatched).
 * Approval: partner-counted unsold stock goes back to lots & warehouse stock, FIFO cost per sold line,
 * SR O/C ledger, retailer due balances, and verified damage claims on the company ledger.
 */
final class TripSettlement
{
    public const NOTES = [1000, 500, 200, 100, 50, 20, 10, 5, 2, 1];

    private static function db(): Database
    {
        return Database::getInstance();
    }

    /** Counted − payable. DMs hand in whole taka, so less than 1 taka is not a gap. */
    public static function cashGap(float $counted, float $payable): float
    {
        $d = round($counted - $payable, 2);

        return abs($d) < 1 ? 0.0 : $d;
    }

    /**
     * Shop credit written by trips: damage kept above the bill, cash taken above the bill, credit taken off a bill.
     *
     * @param list<int> $tripIds
     * @return array<int, array{damage:float, advance:float, use:float}> by trip id
     */
    public static function credits(array $tripIds): array
    {
        $out = array_fill_keys($tripIds, ['damage' => 0.0, 'advance' => 0.0, 'use' => 0.0]);
        if ($tripIds !== []) {
            $ids = implode(',', array_map('intval', $tripIds));
            foreach (self::db()->fetchAll("SELECT trip_id, kind, SUM(amount) AS amt FROM shop_credits WHERE trip_id IN ({$ids}) GROUP BY trip_id, kind") as $r) {
                $out[(int) $r['trip_id']][$r['kind']] = round((float) $r['amt'], 2);
            }
        }

        return $out;
    }

    /** @return array<string, mixed> live figures of a trip (any status) */
    public static function compute(int $tripId): array
    {
        $db = self::db();
        $t = $db->fetch(
            'SELECT t.*, dm.name AS dsr_name, ts.status AS settlement_status, ts.review_note, ts.cash_counted, ts.cash_diff,
                    ts.cash_notes_json, ts.dsr_note, ts.partner_cash_received, ts.partner_cash_diff,
                    ts.partner_damage_amount, ts.partner_damage_note, ts.missing_cost, ts.missing_charge, ts.damage_charge,
                    ts.submitted_at, ts.approved_at, ts.net_payable AS submitted_net
             FROM trips t JOIN delivery_men dm ON dm.id = t.dsr_id LEFT JOIN trip_settlements ts ON ts.trip_id = t.id
             WHERE t.id = ?',
            [$tripId]
        );
        if ($t === null) {
            throw new HttpError('Trip not found.', 404);
        }

        $o = $db->fetch(
            "SELECT COUNT(*) AS orders,
                    COUNT(CASE WHEN status IN ('assigned', 'pending') THEN 1 END) AS pending,
                    COUNT(CASE WHEN status = 'cancelled' THEN 1 END) AS cancelled,
                    COALESCE(SUM(CASE WHEN is_ready_sale = 0 THEN order_sr_total END), 0) AS order_amount,
                    COALESCE(SUM(CASE WHEN is_ready_sale = 0 THEN delivered_base_total END), 0) AS delivered_base,
                    COALESCE(SUM(CASE WHEN is_ready_sale = 0 THEN delivered_sr_total END), 0) AS delivered_sr,
                    COALESCE(SUM(CASE WHEN is_ready_sale = 1 THEN delivered_sr_total END), 0) AS ready_sale,
                    COALESCE(SUM(delivery_oc), 0) AS delivery_oc,
                    COALESCE(SUM(damage_amount), 0) AS damage,
                    COALESCE(SUM(due_amount), 0) AS new_due,
                    COALESCE(SUM(paid_amount), 0) AS paid
             FROM orders WHERE trip_id = ?",
            [$tripId]
        );
        $stops = $db->fetch(
            "SELECT COUNT(*) AS total,
                    COALESCE(SUM(CASE WHEN pending_cnt = 0 THEN 1 ELSE 0 END), 0) AS done
             FROM (
                 SELECT COALESCE(retailer_id, id) AS stop_key,
                        SUM(CASE WHEN status IN ('assigned', 'pending') THEN 1 ELSE 0 END) AS pending_cnt
                 FROM orders
                 WHERE trip_id = ? AND is_ready_sale = 0
                 GROUP BY COALESCE(retailer_id, id)
             ) s",
            [$tripId]
        );
        $load = $db->fetch(
            'SELECT COALESCE(SUM(dispatched_pcs * base_rate_pc), 0) AS load_base,
                    COALESCE(SUM(GREATEST(dispatched_pcs - delivered_pcs, 0) * base_rate_pc), 0) AS return_base,
                    COALESCE(SUM(returned_pcs * base_rate_pc), 0) AS actual_return_base
             FROM trip_van_stocks WHERE trip_id = ?',
            [$tripId]
        );
        $prior = (float) $db->fetch('SELECT COALESCE(SUM(amount), 0) AS a FROM retailer_due_collections WHERE trip_id = ?', [$tripId])['a'];

        $expenseRows = $db->fetchAll(
            'SELECT id, title, category, amount, note, expense_at FROM trip_expenses WHERE trip_id = ? ORDER BY expense_at, id',
            [$tripId]
        );
        $expense = round(array_sum(array_map(static fn(array $e): float => (float) $e['amount'], $expenseRows)), 2);
        $expenseCategories = array_values(array_unique(array_filter(array_map(
            static fn(array $e): string => trim((string) $e['category']),
            $expenseRows
        ))));

        $deliveredSr = (float) $o['delivered_sr'];
        $readySale = (float) $o['ready_sale'];
        $damage = round((float) ($db->fetch('SELECT COALESCE(SUM(amount), 0) AS a FROM delivery_damages WHERE trip_id = ?', [$tripId])['a'] ?? 0), 2);
        $newDue = (float) $o['new_due'];
        $credit = self::credits([$tripId])[$tripId];
        $damageCut = round($damage - $credit['damage'], 2);
        $systemCash = round($deliveredSr + $readySale + $prior + $credit['advance'] - $damageCut - $credit['use'] - $newDue, 2);
        $net = round($systemCash - $expense, 2);

        $live = "o.status <> 'cancelled'";
        $srRows = array_map(static fn(array $r): array => [
            'sr_id' => (int) $r['id'],
            'sr_name' => $r['name'],
            'area' => $r['area'] ?: $r['company'],
            'orders' => (int) $r['orders'],
            'shops' => (int) $r['shops'],
            'order_oc' => (float) $r['order_oc'],
            'delivery_oc' => (float) $r['delivery_oc'],
            'over' => round((float) $r['over_amt'], 2),
            'commission' => round((float) $r['comm_amt'], 2),
            'month' => round((float) $r['month_oc'], 2),
        ], $db->fetchAll(
            "SELECT s.id, s.name, s.area, c.name AS company, COUNT(*) AS orders,
                    COUNT(DISTINCT CASE WHEN {$live} THEN o.retailer_id END) AS shops,
                    SUM(o.order_oc) AS order_oc,
                    SUM(CASE WHEN {$live} THEN o.delivery_oc ELSE 0 END) AS delivery_oc,
                    SUM(CASE WHEN {$live} AND o.delivery_oc > 0 THEN o.delivery_oc ELSE 0 END) AS over_amt,
                    SUM(CASE WHEN {$live} AND o.delivery_oc < 0 THEN o.delivery_oc ELSE 0 END) AS comm_amt,
                    (SELECT COALESCE(SUM(l.amount), 0) FROM sr_oc_ledger l
                      WHERE l.sr_id = s.id AND l.created_at >= DATE_FORMAT(CURDATE(), '%Y-%m-01')) AS month_oc
             FROM orders o JOIN salesmen s ON s.id = o.sr_id JOIN companies c ON c.id = s.company_id
             WHERE o.trip_id = ? GROUP BY s.id, s.name, s.area, c.name ORDER BY s.name",
            [$tripId]
        ));
        $damageByCompany = array_map(static fn(array $r): array => [
            'company_id' => (int) $r['id'], 'company' => $r['name'], 'amount' => round((float) $r['amt'], 2), 'pcs' => (int) $r['pcs'],
        ], $db->fetchAll(
            'SELECT c.id, c.name, SUM(d.amount) AS amt, SUM(d.qty_pcs) AS pcs FROM delivery_damages d JOIN companies c ON c.id = d.company_id
             WHERE d.trip_id = ? GROUP BY c.id, c.name ORDER BY amt DESC',
            [$tripId]
        ));

        $dueRaw = $db->fetchAll(
            'SELECT o.*, r.phone, r.address FROM orders o LEFT JOIN retailers r ON r.id = o.retailer_id
             WHERE o.trip_id = ? AND o.due_amount > 0 ORDER BY o.retailer_name_snapshot',
            [$tripId]
        );
        $dueShopIds = [];
        $dues = [];
        foreach ($dueRaw as $r) {
            $dueShopIds[(string) ($r['retailer_id'] ?? $r['id'])] = true;
            $dues[] = [
                'order_id' => $r['order_code'],
                'retailer' => $r['retailer_name_snapshot'],
                'phone' => $r['phone'] ? Phone::format($r['phone']) : '',
                'area' => (string) $r['address'],
                'order_total' => round((float) $r['delivered_sr_total'] - (float) $r['damage_amount'], 2),
                'paid' => (float) $r['paid_amount'],
                'due' => (float) $r['due_amount'],
            ];
        }

        // Contextual reasons for unsold / returned van stock (cancelled orders or reduced deliveries)
        $reasonMap = [];
        foreach ($db->fetchAll(
            "SELECT oi.product_id, o.retailer_name_snapshot AS retailer, o.status, o.cancel_reason,
                    oi.ordered_pcs, oi.delivered_pcs
             FROM order_items oi
             JOIN orders o ON o.id = oi.order_id
             WHERE o.trip_id = ? AND o.is_ready_sale = 0
               AND (o.status = 'cancelled' OR (o.status NOT IN ('assigned', 'pending') AND oi.ordered_pcs > oi.delivered_pcs))
             ORDER BY o.id, oi.id",
            [$tripId]
        ) as $rr) {
            $pid = (int) $rr['product_id'];
            $shop = trim((string) $rr['retailer']);
            if ($rr['status'] === 'cancelled') {
                $why = preg_replace('/^DSR:\s*/i', '', trim((string) ($rr['cancel_reason'] ?? '')));
                $label = $why !== '' ? "{$shop} · {$why}" : "{$shop} · Cancelled";
            } else {
                $diffPcs = max(0, (int) $rr['ordered_pcs'] - (int) $rr['delivered_pcs']);
                $label = "{$shop} · Reduced ({$diffPcs} pcs)";
            }
            if (!isset($reasonMap[$pid])) {
                $reasonMap[$pid] = [];
            }
            if (!in_array($label, $reasonMap[$pid], true)) {
                $reasonMap[$pid][] = $label;
            }
        }

        $returnItems = [];
        foreach ($db->fetchAll(
            "SELECT v.*, p.name, p.unit_type, p.qty_per_unit, p.image_path, c.name AS company
             FROM trip_van_stocks v
             JOIN products p ON p.id = v.product_id
             JOIN companies c ON c.id = p.company_id
             WHERE v.trip_id = ?
             ORDER BY c.name, p.name",
            [$tripId]
        ) as $v) {
            $pid = (int) $v['product_id'];
            $dispatched = (int) $v['dispatched_pcs'];
            $delivered = (int) $v['delivered_pcs'];
            $expected = max(0, $dispatched - $delivered);
            $savedReturned = (int) $v['returned_pcs'];
            if ($expected === 0 && $savedReturned === 0) {
                continue;
            }
            $reasons = $reasonMap[$pid] ?? [];
            if ($reasons === []) {
                $reasons[] = $dispatched > (int) $v['ordered_pcs'] ? 'Extra van stock' : 'Unsold van stock';
            }
            $reasonSummary = count($reasons) <= 2
                ? implode(' / ', $reasons)
                : $reasons[0] . ' +' . (count($reasons) - 1) . ' more';

            $returnItems[] = Product::visual($pid, (string) $v['name'], $v['image_path']) + [
                'product_id' => $pid,
                'name' => $v['name'],
                'company' => $v['company'],
                'unit_type' => $v['unit_type'],
                'qty_per_unit' => max(1, (int) $v['qty_per_unit']),
                'base_rate' => (float) $v['base_rate_pc'],
                'dispatched_pcs' => $dispatched,
                'delivered_pcs' => $delivered,
                'expected_return_pcs' => $expected,
                'counted_return_pcs' => $t['status'] === 'settled' ? $savedReturned : $expected,
                'reason' => $reasonSummary,
            ];
        }

        $damageItems = array_map(static fn(array $r): array => [
            'id' => (int) $r['id'],
            'retailer' => $r['retailer_name'],
            'product' => $r['product_name'],
            'qty_pcs' => (int) $r['qty_pcs'],
            'amount' => (float) $r['amount'],
            'note' => $r['note'],
        ], $db->fetchAll(
            "SELECT d.id, d.qty_pcs, d.amount, d.note, p.name AS product_name, r.name AS retailer_name
             FROM delivery_damages d
             JOIN products p ON p.id = d.product_id
             JOIN retailers r ON r.id = d.retailer_id
             WHERE d.trip_id = ?
             ORDER BY d.id",
            [$tripId]
        ));

        // Due refused by the partner: money the DM had to give back to the shop
        $refunds = array_map(static fn(array $r): array => [
            'retailer' => $r['name'], 'amount' => (float) $r['paid'], 'done' => $r['returned_at'] !== null, 'at' => $r['returned_at'],
        ], $db->fetchAll(
            "SELECT r.name, q.paid, q.returned_at FROM due_requests q JOIN retailers r ON r.id = q.retailer_id
             WHERE q.trip_id = ? AND q.status = 'rejected' AND q.paid > 0.004 ORDER BY q.id",
            [$tripId]
        ));

        $savedNotes = $t['cash_notes_json'] ? (json_decode((string) $t['cash_notes_json'], true) ?: []) : [];

        return [
            'trip' => [
                'id' => (int) $t['id'],
                'code' => $t['trip_code'],
                'date' => $t['trip_date'],
                'dsr' => $t['dsr_name'],
                'status_key' => $t['status'],
                'status' => Format::status(str_replace('_', ' ', (string) $t['status'])),
                'settlement_status' => $t['settlement_status'],
                'review_note' => $t['review_note'],
                'submitted_at' => $t['submitted_at'],
                'approved_at' => $t['approved_at'],
            ],
            'counts' => [
                'orders' => (int) $o['orders'],
                'pending' => (int) $o['pending'],
                'cancelled' => (int) $o['cancelled'],
                'stops_total' => (int) ($stops['total'] ?? 0),
                'stops_done' => (int) ($stops['done'] ?? 0),
                'due_shops' => count($dueShopIds),
            ],
            'summary' => [
                'order_amount' => (float) $o['order_amount'],
                'total_load' => round((float) $load['load_base'], 2),
                'return_amount' => round((float) ($t['status'] === 'settled' ? $load['actual_return_base'] : $load['return_base']), 2),
                'total_sales_base' => (float) $o['delivered_base'],
                'total_sales_sr' => $deliveredSr,
                'ready_sale' => $readySale,
                'prior_due_collected' => $prior,
                'system_cash' => $systemCash,
                'damaged_amount' => $damageCut,
                'damage_total' => $damage,
                'damage_credit' => $credit['damage'],
                'credit_used' => $credit['use'],
                'shop_advance' => $credit['advance'],
                'daily_expenses' => $expense,
                'expense_categories' => $expenseCategories,
                'delivery_oc' => (float) $o['delivery_oc'],
                'retailer_due' => $newDue,
                'paid' => (float) $o['paid'],
                'net_pay' => $net,
            ],
            'cash' => [
                'counted' => $t['cash_counted'] !== null ? (float) $t['cash_counted'] : null,
                'diff' => $t['cash_diff'] !== null ? (float) $t['cash_diff'] : null,
                'dsr_note' => $t['dsr_note'] !== null && trim((string) $t['dsr_note']) !== '' ? trim((string) $t['dsr_note']) : null,
                'partner_received' => $t['partner_cash_received'] !== null ? (float) $t['partner_cash_received'] : null,
                'partner_diff' => $t['partner_cash_diff'] !== null ? (float) $t['partner_cash_diff'] : null,
            ],
            'damage_review' => [
                'dsr_amount' => $damage,
                'partner_amount' => $t['partner_damage_amount'] !== null ? (float) $t['partner_damage_amount'] : null,
                'partner_note' => $t['partner_damage_note'] !== null && trim((string) $t['partner_damage_note']) !== '' ? trim((string) $t['partner_damage_note']) : null,
                'items' => $damageItems,
                'companies' => $damageByCompany,
            ],
            'return_items' => $returnItems,
            'refunds' => $refunds,
            'charges' => [
                'missing_cost' => $t['missing_cost'] !== null ? (float) $t['missing_cost'] : null,
                'missing' => (float) $t['missing_charge'],
                'damage' => (float) $t['damage_charge'],
            ],
            'expenses' => $expenseRows,
            'notes' => array_map(static fn(int $v): array => ['value' => $v, 'qty' => (int) ($savedNotes[(string) $v] ?? 0)], self::NOTES),
            'sr_oc_rows' => $srRows,
            'due_details' => $dues,
        ];
    }

    /** @param array<int|string, int> $notes denomination => count */
    public static function submit(array $dsr, array $notes, ?string $dsrNote = null): array
    {
        $trip = DsrDelivery::editableTrip($dsr['id']);
        $blocked = DueRequest::blocker((int) $trip['id']);
        if ($blocked !== null) {
            throw new HttpError($blocked, 422);
        }
        $s = self::compute($trip['id']);
        if ($s['counts']['pending'] > 0) {
            throw new HttpError("{$s['counts']['pending']} order(s) are not delivered or cancelled yet. Finish every stop first.", 422);
        }

        $clean = [];
        $counted = 0;
        foreach (self::NOTES as $v) {
            $qty = max(0, (int) ($notes[(string) $v] ?? $notes[$v] ?? 0));
            $clean[(string) $v] = $qty;
            $counted += $v * $qty;
        }
        $sum = $s['summary'];
        $net = $sum['net_pay'];
        $diff = self::cashGap($counted, $net);
        $noteVal = $dsrNote !== null && trim($dsrNote) !== '' ? mb_substr(trim($dsrNote), 0, 255) : null;

        self::db()->transaction(static function (Database $db) use ($trip, $sum, $net, $counted, $diff, $clean, $noteVal): void {
            $db->execute(
                "INSERT INTO trip_settlements (trip_id, total_load_base, return_base, delivered_base_total, delivered_sr_total, ready_sale_total,
                    prior_due_collected, delivery_oc_total, damage_total, expense_total, new_due_total, net_payable, cash_counted, cash_diff,
                    cash_notes_json, dsr_note, partner_cash_received, partner_cash_diff, partner_damage_amount, partner_damage_note,
                    status, review_note, submitted_at)
                 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULL, NULL, NULL, NULL, 'submitted', NULL, NOW())
                 ON DUPLICATE KEY UPDATE total_load_base = VALUES(total_load_base), return_base = VALUES(return_base),
                    delivered_base_total = VALUES(delivered_base_total), delivered_sr_total = VALUES(delivered_sr_total),
                    ready_sale_total = VALUES(ready_sale_total), prior_due_collected = VALUES(prior_due_collected),
                    delivery_oc_total = VALUES(delivery_oc_total), damage_total = VALUES(damage_total), expense_total = VALUES(expense_total),
                    new_due_total = VALUES(new_due_total), net_payable = VALUES(net_payable), cash_counted = VALUES(cash_counted),
                    cash_diff = VALUES(cash_diff), cash_notes_json = VALUES(cash_notes_json), dsr_note = VALUES(dsr_note),
                    partner_cash_received = NULL, partner_cash_diff = NULL, partner_damage_amount = NULL, partner_damage_note = NULL,
                    status = 'submitted', review_note = NULL, submitted_at = NOW()",
                [$trip['id'], $sum['total_load'], $sum['return_amount'], $sum['total_sales_base'], $sum['total_sales_sr'], $sum['ready_sale'],
                    $sum['prior_due_collected'], $sum['delivery_oc'], $sum['damage_total'], $sum['daily_expenses'], $sum['retailer_due'],
                    $net, $counted, $diff, json_encode($clean), $noteVal]
            );
            $db->execute("UPDATE trips SET status = 'in_review' WHERE id = ?", [$trip['id']]);
        });

        return ['net' => $net, 'counted' => $counted, 'diff' => $diff];
    }

    // ---------------------------------------------------------------- partner

    /** @return list<array<string, mixed>> trips that are in review / dispatched / settled in a date range */
    public static function forPartner(int $partnerId, string $from, string $to): array
    {
        return array_map(
            static fn(array $r): array => self::compute((int) $r['id']),
            self::db()->fetchAll(
                "SELECT id FROM trips WHERE partner_id = ? AND status IN ('dispatched', 'in_review', 'settled')
                   AND (status IN ('in_review', 'dispatched') OR trip_date BETWEEN ? AND ?)
                 ORDER BY FIELD(status, 'in_review', 'dispatched', 'settled'), trip_date DESC, id DESC",
                [$partnerId, $from, $to]
            )
        );
    }

    private static function reviewable(int $partnerId, int $tripId): array
    {
        $t = self::db()->fetch('SELECT * FROM trips WHERE id = ? AND partner_id = ? FOR UPDATE', [$tripId, $partnerId]);
        if ($t === null) {
            throw new HttpError('Trip not found.', 404);
        }
        if ($t['status'] !== 'in_review') {
            throw new HttpError("{$t['trip_code']} is not waiting for review.", 422);
        }

        return $t;
    }

    /** Expense types the partner can add while checking a trip: key => [stored category, Bangla title]. */
    public const PARTNER_EXPENSES = [
        'oil' => ['Fuel', 'তেল'],
        'food' => ['Food', 'খাবার'],
        'toll' => ['Toll & Parking', 'টোল'],
        'chada' => ['Other', 'রাস্তার চাঁদা'],
        'fix' => ['Van Repair', 'মেরামত'],
        'load' => ['Helper', 'লেবার'],
        'other' => ['Other', 'অন্য'],
    ];

    /** Partner adds an expense to a trip under review; the amount the DM must hand over drops by it. */
    public static function addExpense(int $partnerId, int $tripId, string $type, float $amount, ?string $place): array
    {
        if (!isset(self::PARTNER_EXPENSES[$type])) {
            throw new HttpError('খরচের ধরন বাছুন।', 422);
        }
        if ($amount <= 0 || $amount > 1000000) {
            throw new HttpError('সঠিক টাকার অঙ্ক লিখুন।', 422, ['amount' => ['সঠিক অঙ্ক লিখুন।']]);
        }
        self::db()->transaction(static function (Database $db) use ($partnerId, $tripId, $type, $amount, $place): void {
            $t = self::reviewable($partnerId, $tripId);
            [$cat, $title] = self::PARTNER_EXPENSES[$type];
            $db->execute(
                'INSERT INTO trip_expenses (trip_id, dsr_id, title, category, amount, note) VALUES (?, ?, ?, ?, ?, ?)',
                [$tripId, $t['dsr_id'], $title, $cat, round($amount, 2), $place !== null && trim($place) !== '' ? mb_substr(trim($place), 0, 255) : null]
            );
            self::refreshNet($db, $tripId);
        });

        return self::compute($tripId);
    }

    public static function deleteExpense(int $partnerId, int $tripId, int $expenseId): array
    {
        self::db()->transaction(static function (Database $db) use ($partnerId, $tripId, $expenseId): void {
            self::reviewable($partnerId, $tripId);
            if ($db->execute('DELETE FROM trip_expenses WHERE id = ? AND trip_id = ?', [$expenseId, $tripId]) === 0) {
                throw new HttpError('খরচটি পাওয়া যায়নি।', 404);
            }
            self::refreshNet($db, $tripId);
        });

        return self::compute($tripId);
    }

    /** Re-derives the submitted expense total, amount due and cash difference after an expense change. */
    private static function refreshNet(Database $db, int $tripId): void
    {
        $exp = (float) $db->fetch('SELECT COALESCE(SUM(amount), 0) AS a FROM trip_expenses WHERE trip_id = ?', [$tripId])['a'];
        $net = round(self::compute($tripId)['summary']['system_cash'] - $exp, 2);
        $db->execute(
            'UPDATE trip_settlements SET expense_total = ?, net_payable = ?, cash_diff = IF(ABS(cash_counted - ?) < 1, 0, ROUND(cash_counted - ?, 2)) WHERE trip_id = ?',
            [round($exp, 2), $net, $net, $net, $tripId]
        );
    }

    public static function sendBack(int $partnerId, int $tripId, string $note): void
    {
        self::db()->transaction(static function (Database $db) use ($partnerId, $tripId, $note): void {
            self::reviewable($partnerId, $tripId);
            $db->execute("UPDATE trip_settlements SET status = 'returned', review_note = ? WHERE trip_id = ?", [$note, $tripId]);
            $db->execute("UPDATE trips SET status = 'dispatched' WHERE id = ?", [$tripId]);
        });
    }

    /**
     * Partner approves a submitted settlement with verified cash received, counted returned goods, and verified damage.
     *
     * Goods that did not come back need a choice (missing_fix): "dm" writes them to the DM at dealer price, "loss" is the
     * partner's loss. Damage the partner lowers is written to the DM unless damage_fix = "loss".
     *
     * @param array{cash_received?:float|int|string|null, returns?:array<int|string, int|string>, missing_fix?:?string, damage_amount?:float|int|string|null, damage_fix?:?string, damage_note?:?string} $input
     * @return array{cash_received:float, cash_diff:float, restocked_pcs:int, damage_amount:float, missing_pcs:int, missing_charge:float, damage_charge:float}
     */
    public static function approve(int $partnerId, int $tripId, int $approverUserId, array $input = []): array
    {
        return self::db()->transaction(static function (Database $db) use ($partnerId, $tripId, $approverUserId, $input): array {
            $trip = self::reviewable($partnerId, $tripId);
            $ts = $db->fetch('SELECT * FROM trip_settlements WHERE trip_id = ? FOR UPDATE', [$tripId]);
            if ($ts === null) {
                throw new HttpError('Settlement submission record not found.', 422);
            }

            $netPay = (float) $ts['net_payable'];
            $dsrCash = (float) $ts['cash_counted'];
            $dsrDamage = (float) $ts['damage_total'];

            $cashReceived = $dsrCash;
            if (array_key_exists('cash_received', $input) && $input['cash_received'] !== null && $input['cash_received'] !== '') {
                if (!is_numeric($input['cash_received']) || (float) $input['cash_received'] < 0) {
                    throw new HttpError('Enter a valid cash amount received.', 422);
                }
                $cashReceived = round((float) $input['cash_received'], 2);
            }
            $partnerCashDiff = self::cashGap($cashReceived, $netPay);

            // Verified damage per company (company_id => amount); its sum becomes the verified total
            $damageByCo = [];
            foreach ((is_array($input['damage_by_company'] ?? null) ? $input['damage_by_company'] : []) as $cid => $amt) {
                if (!is_numeric($amt) || (float) $amt < 0) {
                    throw new HttpError('Enter a valid damage value.', 422);
                }
                $damageByCo[(int) $cid] = round((float) $amt, 2);
            }
            if ($damageByCo !== []) {
                $input['damage_amount'] = array_sum($damageByCo);
            }

            $partnerDamage = $dsrDamage;
            if (array_key_exists('damage_amount', $input) && $input['damage_amount'] !== null && $input['damage_amount'] !== '') {
                if (!is_numeric($input['damage_amount']) || (float) $input['damage_amount'] < 0) {
                    throw new HttpError('Enter a valid damage value.', 422);
                }
                $partnerDamage = round((float) $input['damage_amount'], 2);
            }
            $damageNoteRaw = trim((string) ($input['damage_note'] ?? ''));
            $partnerDamageNote = $damageNoteRaw !== '' ? mb_substr($damageNoteRaw, 0, 255) : null;

            $returnsInput = is_array($input['returns'] ?? null) ? $input['returns'] : [];

            // 1. Partner-counted unsold stock back to lots (newest allocations first) + FIFO cost of sold lines
            $vans = $db->fetchAll('SELECT * FROM trip_van_stocks WHERE trip_id = ?', [$tripId]);
            $totalRestocked = 0;
            $actualReturnBase = 0.0;
            $missingPcs = 0;
            $missingBase = 0.0;
            $missingCost = 0.0;
            foreach ($vans as $v) {
                $pid = (int) $v['product_id'];
                $dispatched = (int) $v['dispatched_pcs'];
                $expected = max(0, $dispatched - (int) $v['delivered_pcs']);

                $rawReturn = $returnsInput[(string) $pid] ?? $returnsInput[$pid] ?? null;
                if ($rawReturn !== null && $rawReturn !== '') {
                    if (!is_numeric($rawReturn) || (int) $rawReturn < 0 || (int) $rawReturn > $expected) {
                        $name = $db->fetch('SELECT name FROM products WHERE id = ?', [$pid])['name'] ?? '';
                        throw new HttpError("{$name}: সর্বোচ্চ {$expected} পিস ফেরত হতে পারে, বাকিটা দোকানে বিক্রি দেখানো আছে। বেশি মাল এলে হিসাবটা DM-কে ফেরত পাঠিয়ে ডেলিভারি ঠিক করান।", 422);
                    }
                    $return = (int) $rawReturn;
                } else {
                    $return = $expected;
                }

                $allocs = $db->fetchAll(
                    'SELECT a.*, l.received_date FROM trip_stock_allocations a JOIN lot_items li ON li.id = a.lot_item_id JOIN lots l ON l.id = li.lot_id
                     WHERE a.trip_id = ? AND a.product_id = ? ORDER BY l.received_date DESC, a.lot_item_id DESC',
                    [$tripId, $pid]
                );
                $left = $return;
                $soldLayers = [];
                foreach ($allocs as $a) {
                    $back = min($left, (int) $a['dispatched_pcs']);
                    $left -= $back;
                    $sold = (int) $a['dispatched_pcs'] - $back;
                    $db->execute('UPDATE trip_stock_allocations SET returned_pcs = ?, sold_pcs = ? WHERE id = ?', [$back, $sold, $a['id']]);
                    if ($back > 0) {
                        $db->execute('UPDATE lot_items SET remaining_pcs = remaining_pcs + ? WHERE id = ?', [$back, $a['lot_item_id']]);
                    }
                    if ($sold > 0) {
                        $soldLayers[] = ['pcs' => $sold, 'cost' => (float) $a['company_price_per_pc']];
                    }
                }
                if ($return > 0) {
                    $db->execute('UPDATE products SET stock_pcs = stock_pcs + ? WHERE id = ?', [$return, $pid]);
                }
                $db->execute('UPDATE trip_van_stocks SET returned_pcs = ? WHERE id = ?', [$return, $v['id']]);
                $totalRestocked += $return;
                $actualReturnBase += $return * (float) $v['base_rate_pc'];

                // Oldest layers to earliest order lines
                $soldLayers = array_reverse($soldLayers);
                foreach ($db->fetchAll(
                    "SELECT oi.id, oi.delivered_pcs FROM order_items oi JOIN orders o ON o.id = oi.order_id
                     WHERE o.trip_id = ? AND oi.product_id = ? AND o.status <> 'cancelled' AND oi.delivered_pcs > 0 ORDER BY o.id, oi.id",
                    [$tripId, $pid]
                ) as $line) {
                    $need = (int) $line['delivered_pcs'];
                    $cost = 0.0;
                    while ($need > 0 && $soldLayers !== []) {
                        $take = min($need, $soldLayers[0]['pcs']);
                        $cost += $take * $soldLayers[0]['cost'];
                        $need -= $take;
                        $soldLayers[0]['pcs'] -= $take;
                        if ($soldLayers[0]['pcs'] === 0) {
                            array_shift($soldLayers);
                        }
                    }
                    $db->execute('UPDATE order_items SET fifo_cost_total = ? WHERE id = ?', [round($cost, 2), $line['id']]);
                }

                // What is neither sold nor back is missing
                $missingPcs += $expected - $return;
                $missingBase += ($expected - $return) * (float) $v['base_rate_pc'];
                foreach ($soldLayers as $layer) {
                    $missingCost += $layer['pcs'] * $layer['cost'];
                }
            }

            $missingFix = (string) ($input['missing_fix'] ?? '');
            if ($missingPcs > 0 && !in_array($missingFix, ['dm', 'loss'], true)) {
                throw new HttpError("ভ্যানে {$missingPcs} পিস মাল কম (৳ " . number_format($missingBase, 2) . ')। DM-এর নামে লিখবেন নাকি লোকসান ধরবেন — বাছুন।', 422, ['missing_fix' => ['একটা বাছুন।']]);
            }
            $missingCharge = $missingPcs > 0 && $missingFix === 'dm' ? round($missingBase, 2) : 0.0;
            $damageCharge = ($input['damage_fix'] ?? null) === 'loss' ? 0.0 : round(max(0.0, $dsrDamage - $partnerDamage), 2);
            foreach ([[$missingCharge, "হারানো মাল {$missingPcs} পিস"], [$damageCharge, 'ড্যামেজ মেলেনি']] as [$charge, $why]) {
                if ($charge > 0.004) {
                    $db->execute(
                        "INSERT INTO dsr_adjustments (partner_id, dsr_id, kind, amount, adj_date, note, created_by) VALUES (?, ?, 'short', ?, ?, ?, ?)",
                        [$partnerId, $trip['dsr_id'], $charge, $trip['trip_date'], $why . ' · ' . $trip['trip_code'], $approverUserId]
                    );
                }
            }

            // 2. SR O/C ledger (delivery O/C of each SR on this trip; partner may correct the net per SR)
            $ocInput = is_array($input['sr_oc'] ?? null) ? $input['sr_oc'] : [];
            $reasonInput = is_array($input['sr_oc_reason'] ?? null) ? $input['sr_oc_reason'] : [];
            foreach ($db->fetchAll(
                "SELECT sr_id, SUM(delivery_oc) AS oc FROM orders WHERE trip_id = ? AND sr_id IS NOT NULL AND status <> 'cancelled' GROUP BY sr_id",
                [$tripId]
            ) as $r) {
                $rawOc = $ocInput[(string) $r['sr_id']] ?? null;
                if ($rawOc !== null && $rawOc !== '' && !is_numeric($rawOc)) {
                    throw new HttpError('Enter a valid SR over / commission value.', 422);
                }
                $oc = round($rawOc !== null && $rawOc !== '' ? (float) $rawOc : (float) $r['oc'], 2);
                $why = trim((string) ($reasonInput[(string) $r['sr_id']] ?? ''));
                if (abs($oc - round((float) $r['oc'], 2)) > 0.004 && $why === '') {
                    throw new HttpError('SR-এর ওভার/কমিশন বদলালে কারণ লিখুন।', 422);
                }
                if (abs($oc) < 0.005) {
                    continue;
                }
                $db->execute(
                    "INSERT INTO sr_oc_ledger (partner_id, sr_id, trip_id, entry_type, amount, note) VALUES (?, ?, ?, 'delivery_oc', ?, ?)",
                    [$partnerId, $r['sr_id'], $tripId, $oc, mb_substr('Delivery O/C ' . $trip['trip_code'] . ($why !== '' ? ' · কারণ: ' . $why : ''), 0, 255)]
                );
                $db->execute('UPDATE salesmen SET oc_balance = oc_balance + ? WHERE id = ?', [$oc, $r['sr_id']]);
            }

            // 3. Retailer due balances: + new due, − old due collected
            foreach ($db->fetchAll(
                "SELECT retailer_id, SUM(due_amount) AS due FROM orders WHERE trip_id = ? AND retailer_id IS NOT NULL AND due_amount > 0 GROUP BY retailer_id",
                [$tripId]
            ) as $r) {
                $db->execute('UPDATE retailers SET due_balance = due_balance + ? WHERE id = ?', [$r['due'], $r['retailer_id']]);
            }
            foreach ($db->fetchAll('SELECT retailer_id, SUM(amount) AS amt FROM retailer_due_collections WHERE trip_id = ? GROUP BY retailer_id', [$tripId]) as $r) {
                $db->execute('UPDATE retailers SET due_balance = GREATEST(due_balance - ?, 0) WHERE id = ?', [$r['amt'], $r['retailer_id']]);
            }

            // 4. Damage claims: company bears verified damage cost (scaled proportionally if partner adjusted total)
            if ($partnerDamage > 0) {
                $ratio = ($dsrDamage > 0 && abs($partnerDamage - $dsrDamage) > 0.004)
                    ? ($partnerDamage / $dsrDamage)
                    : 1.0;
                foreach ($db->fetchAll(
                    'SELECT d.company_id, SUM(d.qty_pcs * COALESCE(d.cost_pc, p.company_price)) AS cost, SUM(d.amount) AS amt FROM delivery_damages d JOIN products p ON p.id = d.product_id
                     WHERE d.trip_id = ? AND d.claimed_to_company = 0 GROUP BY d.company_id',
                    [$tripId]
                ) as $r) {
                    $coRatio = $ratio;
                    if (isset($damageByCo[(int) $r['company_id']])) {
                        $coRatio = (float) $r['amt'] > 0 ? $damageByCo[(int) $r['company_id']] / (float) $r['amt'] : 0.0;
                    }
                    $claim = round((float) $r['cost'] * $coRatio, 2);
                    if ($claim <= 0) {
                        continue;
                    }
                    $db->execute(
                        "INSERT INTO company_ledger (partner_id, company_id, ref_type, ref_id, debit, credit, note, entry_date)
                         VALUES (?, ?, 'damage_claim', ?, 0, ?, ?, ?)",
                        [$partnerId, $r['company_id'], $tripId, $claim, 'Damage returns ' . $trip['trip_code'], date('Y-m-d')]
                    );
                }
            }
            $db->execute('UPDATE delivery_damages SET claimed_to_company = 1 WHERE trip_id = ?', [$tripId]);

            $db->execute(
                "UPDATE trip_settlements
                 SET return_base = ?, partner_cash_received = ?, partner_cash_diff = ?,
                     partner_damage_amount = ?, partner_damage_note = ?, missing_cost = ?, missing_charge = ?, damage_charge = ?,
                     status = 'approved', approved_by = ?, approved_at = NOW()
                 WHERE trip_id = ?",
                [round($actualReturnBase, 2), $cashReceived, $partnerCashDiff, $partnerDamage, $partnerDamageNote,
                    round($missingCost, 2), $missingCharge, $damageCharge, $approverUserId, $tripId]
            );
            $db->execute("UPDATE trips SET status = 'settled', settled_at = NOW() WHERE id = ?", [$tripId]);

            return [
                'cash_received' => $cashReceived,
                'cash_diff' => $partnerCashDiff,
                'restocked_pcs' => $totalRestocked,
                'damage_amount' => $partnerDamage,
                'missing_pcs' => $missingPcs,
                'missing_charge' => $missingCharge,
                'damage_charge' => $damageCharge,
            ];
        });
    }
}
