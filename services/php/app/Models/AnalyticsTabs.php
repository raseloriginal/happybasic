<?php

declare(strict_types=1);

namespace App\Models;

use Core\Database;

/** Data for the stock, team, shops and money tabs of partner analytics. */
final class AnalyticsTabs
{
    /** Value of goods taken back later, per order. */
    private const BACK = "(SELECT order_id, SUM(amount) AS amt FROM due_entries WHERE kind = 'return' GROUP BY order_id)";

    private static function db(): Database
    {
        return Database::getInstance();
    }

    /**
     * Extra WHERE conditions for the chosen filters.
     *
     * @param array<string, ?int> $f
     * @param array<string, string> $columns filter key => column
     * @return array{0:string, 1:list<int>}
     */
    private static function where(array $f, array $columns): array
    {
        $sql = '';
        $args = [];
        foreach ($columns as $key => $column) {
            if ($f[$key] !== null) {
                $sql .= " AND {$column} = ?";
                $args[] = $f[$key];
            }
        }

        return [$sql, $args];
    }

    /**
     * One row per product. Selling speed comes from the chosen period, stock is as of now.
     *
     * @return list<array<string, mixed>>
     */
    public static function products(int $partnerId, string $from, string $to, array $f): array
    {
        $days = (new \DateTimeImmutable($from))->diff(new \DateTimeImmutable($to))->days + 1;
        $date = Analytics::dateOf($f);
        [$where, $args] = self::where($f, ['company' => 'p.company_id', 'category' => 'p.category_id', 'product' => 'p.id']);
        $rows = self::db()->fetchAll(
            "SELECT p.id, p.name, p.stock_pcs, p.qty_per_unit, p.unit_type,
                    COALESCE(l.value, 0) AS value, l.expire_date, COALESCE(s.pcs, 0) AS sold, COALESCE(d.pcs, 0) AS damaged, COALESCE(d.amount, 0) AS damage_amount
             FROM products p
             LEFT JOIN (SELECT product_id, SUM(remaining_pcs * company_price_per_pc) AS value, MIN(expire_date) AS expire_date
                        FROM lot_items WHERE remaining_pcs > 0 GROUP BY product_id) l ON l.product_id = p.id
             LEFT JOIN (SELECT oi.product_id, SUM(oi.delivered_pcs - oi.back_pcs) AS pcs FROM order_items oi JOIN orders o ON o.id = oi.order_id LEFT JOIN trips t ON t.id = o.trip_id
                        WHERE o.partner_id = ? AND o.status <> 'cancelled' AND {$date} BETWEEN ? AND ? GROUP BY oi.product_id) s ON s.product_id = p.id
             LEFT JOIN (SELECT x.product_id, SUM(x.qty_pcs) AS pcs, SUM(x.amount) AS amount FROM delivery_damages x JOIN trips t ON t.id = x.trip_id
                        WHERE t.partner_id = ? AND t.trip_date BETWEEN ? AND ? GROUP BY x.product_id) d ON d.product_id = p.id
             WHERE p.partner_id = ? AND p.deleted_at IS NULL{$where}
             ORDER BY sold DESC, p.name",
            array_merge([$partnerId, $from, $to, $partnerId, $from, $to, $partnerId], $args)
        );

        return array_map(static function (array $r) use ($days): array {
            $stock = (int) $r['stock_pcs'];
            $rate = (int) $r['sold'] / $days;

            return [
                'id' => (int) $r['id'],
                'name' => (string) $r['name'],
                'qpu' => max(1, (int) $r['qty_per_unit']),
                'unit' => (string) $r['unit_type'],
                'stock' => $stock,
                'value' => (float) $r['value'],
                'sold' => (int) $r['sold'],
                'cover' => $rate > 0 ? (int) floor(max(0, $stock) / $rate) : null,
                'reorder' => (int) max(0, ceil($rate * 30 - $stock)),
                'expire' => $r['expire_date'],
                'damaged' => (int) $r['damaged'],
                'damage_amount' => (float) $r['damage_amount'],
            ];
        }, $rows);
    }

    /** @return list<array<string, mixed>> one row per SR */
    public static function srs(int $partnerId, string $from, string $to, array $f): array
    {
        [$where, $args] = self::where($f, ['company' => 's.company_id', 'sr' => 's.id']);
        $date = Analytics::dateOf($f);

        return self::db()->fetchAll(
            "SELECT s.id, s.name, COALESCE(NULLIF(s.area, ''), 'এলাকা দেওয়া নেই') AS area,
                    COUNT(CASE WHEN o.status <> 'cancelled' THEN 1 END) AS orders,
                    COUNT(CASE WHEN o.status = 'cancelled' THEN 1 END) AS cancelled,
                    COUNT(DISTINCT CASE WHEN o.status <> 'cancelled' THEN o.retailer_id END) AS shops,
                    COALESCE(SUM(CASE WHEN o.status <> 'cancelled' THEN o.order_sr_total END), 0) AS ordered,
                    COALESCE(SUM(CASE WHEN o.status <> 'cancelled' THEN o.delivered_sr_total - COALESCE(b.amt, 0) END), 0) AS delivered,
                    COALESCE(SUM(CASE WHEN o.status <> 'cancelled' THEN o.due_amount END), 0) AS due
             FROM salesmen s
             LEFT JOIN (orders o LEFT JOIN trips t ON t.id = o.trip_id) ON o.sr_id = s.id AND o.partner_id = s.partner_id AND {$date} BETWEEN ? AND ?
             LEFT JOIN " . self::BACK . " b ON b.order_id = o.id
             WHERE s.partner_id = ? AND s.deleted_at IS NULL{$where}
             GROUP BY s.id, s.name, s.area ORDER BY delivered DESC, s.name",
            array_merge([$from, $to, $partnerId], $args)
        );
    }

    /** @return list<array<string, mixed>> one row per delivery man */
    public static function dsrs(int $partnerId, string $from, string $to, array $f): array
    {
        [$where, $args] = self::where($f, ['dsr' => 'm.id']);
        $trips = 't.partner_id = ? AND t.trip_date BETWEEN ? AND ?';
        $range = [$partnerId, $from, $to];

        return self::db()->fetchAll(
            "SELECT m.id, m.name,
                    COALESCE(o.trips, 0) AS trips, COALESCE(o.ordered, 0) AS ordered, COALESCE(o.delivered, 0) AS delivered, COALESCE(o.due, 0) AS due,
                    COALESCE(c.amount, 0) AS collected, COALESCE(e.amount, 0) AS expense,
                    COALESCE(a.present, 0) AS present, COALESCE(a.absent, 0) AS absent, COALESCE(a.late, 0) AS late,
                    COALESCE(sal.amount, 0) AS salary, COALESCE(adv.amount, 0) AS advance, COALESCE(sh.amount, 0) AS short_amount
             FROM delivery_men m
             LEFT JOIN (SELECT t.dsr_id, COUNT(DISTINCT t.id) AS trips, SUM(o.order_sr_total) AS ordered, SUM(o.delivered_sr_total - COALESCE(b.amt, 0)) AS delivered, SUM(o.due_amount) AS due
                        FROM trips t JOIN orders o ON o.trip_id = t.id AND o.status <> 'cancelled' LEFT JOIN " . self::BACK . " b ON b.order_id = o.id WHERE {$trips} GROUP BY t.dsr_id) o ON o.dsr_id = m.id
             LEFT JOIN (SELECT t.dsr_id, SUM(x.amount) AS amount FROM retailer_due_collections x JOIN trips t ON t.id = x.trip_id WHERE {$trips} GROUP BY t.dsr_id) c ON c.dsr_id = m.id
             LEFT JOIN (SELECT t.dsr_id, SUM(x.amount) AS amount FROM trip_expenses x JOIN trips t ON t.id = x.trip_id WHERE {$trips} GROUP BY t.dsr_id) e ON e.dsr_id = m.id
             LEFT JOIN (SELECT dsr_id, SUM(status = 'present') + SUM(status = 'half') / 2 AS present, SUM(status = 'absent') AS absent, SUM(late_min > 0) AS late
                        FROM dsr_attendance WHERE partner_id = ? AND work_date BETWEEN ? AND ? GROUP BY dsr_id) a ON a.dsr_id = m.id
             LEFT JOIN (SELECT dsr_id, SUM(amount) AS amount FROM dsr_salary_payments WHERE partner_id = ? AND paid_on BETWEEN ? AND ? GROUP BY dsr_id) sal ON sal.dsr_id = m.id
             LEFT JOIN (SELECT dsr_id, SUM(amount) AS amount FROM dsr_advances WHERE partner_id = ? AND given_on BETWEEN ? AND ? GROUP BY dsr_id) adv ON adv.dsr_id = m.id
             LEFT JOIN (SELECT dsr_id, SUM(amount) AS amount FROM dsr_adjustments WHERE kind = 'short' AND partner_id = ? AND adj_date BETWEEN ? AND ? GROUP BY dsr_id) sh ON sh.dsr_id = m.id
             WHERE m.partner_id = ? AND m.deleted_at IS NULL{$where}
             ORDER BY delivered DESC, m.name",
            array_merge($range, $range, $range, $range, $range, $range, $range, [$partnerId], $args)
        );
    }

    /**
     * Shops that have ever ordered from this partner, with their figures for the period.
     *
     * @return list<array<string, mixed>>
     */
    public static function shops(int $partnerId, string $from, string $to, array $f): array
    {
        [$where, $args] = self::where($f, ['company' => 'o.company_id', 'sr' => 'o.sr_id']);
        $date = Analytics::dateOf($f);

        return self::db()->fetchAll(
            "SELECT r.id, r.name, r.phone, r.lat, r.lng, MAX(o.order_date) AS last_order,
                    DATEDIFF(CURDATE(), MAX(o.order_date)) AS idle_days,
                    COUNT(CASE WHEN {$date} BETWEEN ? AND ? THEN 1 END) AS orders,
                    COALESCE(SUM(CASE WHEN {$date} BETWEEN ? AND ? THEN o.delivered_sr_total - COALESCE(b.amt, 0) END), 0) AS sales,
                    COALESCE(SUM(CASE WHEN {$date} BETWEEN ? AND ? THEN o.due_amount END), 0) AS due,
                    COALESCE(SUM(o.delivered_sr_total - COALESCE(b.amt, 0)), 0) AS lifetime
             FROM orders o JOIN retailers r ON r.id = o.retailer_id LEFT JOIN trips t ON t.id = o.trip_id
             LEFT JOIN " . self::BACK . " b ON b.order_id = o.id
             WHERE o.partner_id = ? AND o.status <> 'cancelled'{$where}
             GROUP BY r.id, r.name, r.phone, r.lat, r.lng ORDER BY sales DESC, lifetime DESC",
            array_merge([$from, $to, $from, $to, $from, $to, $partnerId], $args)
        );
    }

    /** Cash, unpaid dues (as of now), expenses and company balances. */
    public static function money(int $partnerId, string $from, string $to): array
    {
        $db = self::db();
        $args = [$partnerId, $from, $to];

        $cash = $db->fetch(
            "SELECT COALESCE(SUM(COALESCE(s.partner_cash_received, s.cash_counted)), 0) AS received,
                    COALESCE(SUM(LEAST(COALESCE(s.partner_cash_diff, s.cash_diff, 0), 0)), 0) AS short_amount,
                    COALESCE(SUM(GREATEST(COALESCE(s.partner_cash_diff, s.cash_diff, 0), 0)), 0) AS over_amount
             FROM trips t JOIN trip_settlements s ON s.trip_id = t.id
             WHERE t.partner_id = ? AND t.status = 'settled' AND t.trip_date BETWEEN ? AND ?",
            $args
        );
        $warehouse = $db->fetch('SELECT COALESCE(SUM(paid), 0) AS v FROM ready_sales WHERE partner_id = ? AND sale_date BETWEEN ? AND ?', $args);
        $paid = $db->fetch("SELECT COALESCE(SUM(credit), 0) AS v FROM company_ledger WHERE partner_id = ? AND ref_type = 'payment' AND entry_date BETWEEN ? AND ?", $args);
        $expenses = $db->fetchAll(
            "SELECT COALESCE(NULLIF(x.category, ''), 'other') AS category, SUM(x.amount) AS amount
             FROM trip_expenses x JOIN trips t ON t.id = x.trip_id
             WHERE t.partner_id = ? AND t.trip_date BETWEEN ? AND ? GROUP BY 1 ORDER BY amount DESC",
            $args
        );

        $aging = ['০–৭ দিন' => 0.0, '৮–১৫ দিন' => 0.0, '১৬–৩০ দিন' => 0.0, '৩০ দিনের বেশি' => 0.0];
        foreach (Due::all($partnerId) as $d) {
            if ($d['state'] !== 'done') {
                $bucket = $d['age'] <= 7 ? '০–৭ দিন' : ($d['age'] <= 15 ? '৮–১৫ দিন' : ($d['age'] <= 30 ? '১৬–৩০ দিন' : '৩০ দিনের বেশি'));
                $aging[$bucket] += $d['remaining'];
            }
        }

        return [
            'trip_cash' => (float) $cash['received'],
            'short' => abs((float) $cash['short_amount']),
            'over' => (float) $cash['over_amount'],
            'warehouse_cash' => (float) $warehouse['v'],
            'paid_companies' => (float) $paid['v'],
            'expenses' => $expenses,
            'aging' => $aging,
            'companies' => CompanyLedger::summary($partnerId),
        ];
    }
}
