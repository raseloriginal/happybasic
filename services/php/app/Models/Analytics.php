<?php

declare(strict_types=1);

namespace App\Models;

use Core\Database;

/**
 * Partner analytics. Sales = delivered pcs, less pieces taken back later, at the partner's base rate. Dated by
 * order date, or by delivery date (trip date, same as day closing) when $f['basis'] is "delivery".
 * Profit counts only lines whose FIFO cost is posted (settled trips and warehouse ready sales),
 * using the same formula as day closing.
 */
final class Analytics
{
    private const PCS = '(oi.delivered_pcs - oi.back_pcs)';
    private const SALE = self::PCS . ' * oi.base_rate_pc';
    private const COSTED = 'CASE WHEN oi.fifo_cost_total > 0 THEN ' . self::PCS . ' * oi.base_rate_pc END';
    private const PROFIT = 'CASE WHEN oi.fifo_cost_total > 0 THEN ' . self::PCS . ' * oi.base_rate_pc - (oi.fifo_cost_total - oi.back_cost) ELSE 0 END';

    /** SQL date an order (alias o, trip alias t) is counted on. */
    public static function dateOf(array $f): string
    {
        return ($f['basis'] ?? 'order') === 'delivery' ? 'COALESCE(t.trip_date, o.order_date)' : 'o.order_date';
    }

    /**
     * Shared FROM/WHERE for every line-level query.
     *
     * @param array{company:?int, category:?int, product:?int, sr:?int, dsr:?int} $f
     * @return array{0:string, 1:list<mixed>}
     */
    private static function base(int $partnerId, string $from, string $to, array $f): array
    {
        $sql = "FROM order_items oi
                JOIN orders o ON o.id = oi.order_id
                JOIN products p ON p.id = oi.product_id
                LEFT JOIN trips t ON t.id = o.trip_id
                WHERE o.partner_id = ? AND " . self::dateOf($f) . " BETWEEN ? AND ? AND o.status <> 'cancelled'";
        $args = [$partnerId, $from, $to];
        foreach (['company' => 'o.company_id', 'category' => 'p.category_id', 'product' => 'oi.product_id', 'sr' => 'o.sr_id', 'dsr' => 't.dsr_id'] as $key => $column) {
            if ($f[$key] !== null) {
                $sql .= " AND {$column} = ?";
                $args[] = $f[$key];
            }
        }

        return [$sql, $args];
    }

    /** @return array{orders:int, shops:int, ordered:float, sales:float, costed:float, profit:float, margin:float, delivered_pct:float} */
    public static function totals(int $partnerId, string $from, string $to, array $f): array
    {
        [$sql, $args] = self::base($partnerId, $from, $to, $f);
        $r = Database::getInstance()->fetch(
            'SELECT COUNT(DISTINCT o.id) AS orders, COUNT(DISTINCT o.retailer_id) AS shops,
                    COALESCE(SUM(oi.ordered_pcs * oi.base_rate_pc), 0) AS ordered,
                    COALESCE(SUM(' . self::SALE . '), 0) AS sales,
                    COALESCE(SUM(' . self::COSTED . '), 0) AS costed,
                    COALESCE(SUM(' . self::PROFIT . '), 0) AS profit ' . $sql,
            $args
        );
        $ordered = (float) $r['ordered'];
        $sales = (float) $r['sales'];
        $costed = (float) $r['costed'];
        $profit = (float) $r['profit'];

        return [
            'orders' => (int) $r['orders'],
            'shops' => (int) $r['shops'],
            'ordered' => $ordered,
            'sales' => $sales,
            'costed' => $costed,
            'profit' => $profit,
            'margin' => $costed > 0 ? round($profit / $costed * 100, 1) : 0.0,
            'delivered_pct' => $ordered > 0 ? round($sales / $ordered * 100, 1) : 0.0,
        ];
    }

    /** Order-level money (cannot be split by product or category). */
    public static function newDue(int $partnerId, string $from, string $to, array $f): float
    {
        $sql = "SELECT COALESCE(SUM(o.due_amount), 0) AS due FROM orders o LEFT JOIN trips t ON t.id = o.trip_id
                WHERE o.partner_id = ? AND " . self::dateOf($f) . " BETWEEN ? AND ? AND o.status <> 'cancelled'";
        $args = [$partnerId, $from, $to];
        foreach (['company' => 'o.company_id', 'sr' => 'o.sr_id', 'dsr' => 't.dsr_id'] as $key => $column) {
            if ($f[$key] !== null) {
                $sql .= " AND {$column} = ?";
                $args[] = $f[$key];
            }
        }

        return (float) Database::getInstance()->fetch($sql, $args)['due'];
    }

    /**
     * Sales and profit per day, or per month for ranges over 62 days.
     *
     * @return list<array{key:string, sales:float, profit:float}>
     */
    public static function series(int $partnerId, string $from, string $to, array $f): array
    {
        $start = new \DateTimeImmutable($from);
        $end = new \DateTimeImmutable($to);
        $monthly = $start->diff($end)->days > 62;
        $keyFormat = $monthly ? 'Y-m' : 'Y-m-d';

        [$sql, $args] = self::base($partnerId, $from, $to, $f);
        $rows = Database::getInstance()->fetchAll(
            "SELECT DATE_FORMAT(" . self::dateOf($f) . ", '" . ($monthly ? '%Y-%m' : '%Y-%m-%d') . "') AS k,
                    COALESCE(SUM(" . self::SALE . '), 0) AS sales, COALESCE(SUM(' . self::PROFIT . "), 0) AS profit {$sql} GROUP BY k",
            $args
        );
        $byKey = array_column($rows, null, 'k');

        $out = [];
        for ($d = $monthly ? $start->modify('first day of this month') : $start; $d <= $end; $d = $d->modify($monthly ? '+1 month' : '+1 day')) {
            $k = $d->format($keyFormat);
            $out[] = ['key' => $k, 'sales' => (float) ($byKey[$k]['sales'] ?? 0), 'profit' => (float) ($byKey[$k]['profit'] ?? 0)];
        }

        return $out;
    }

    /**
     * Totals grouped by product, company, SR or weekday, biggest sales first.
     *
     * @return list<array{id:int, name:string, pcs:int, sales:float, profit:float, margin:float}>
     */
    public static function breakdown(int $partnerId, string $from, string $to, array $f, string $by): array
    {
        [$id, $name] = [
            'product' => ['oi.product_id', 'p.name'],
            'company' => ['o.company_id', '(SELECT c.name FROM companies c WHERE c.id = o.company_id)'],
            'sr' => ['o.sr_id', '(SELECT s.name FROM salesmen s WHERE s.id = o.sr_id)'],
            'weekday' => ['DAYOFWEEK(' . self::dateOf($f) . ')', 'DAYOFWEEK(' . self::dateOf($f) . ')'],
        ][$by];

        [$sql, $args] = self::base($partnerId, $from, $to, $f);
        $rows = Database::getInstance()->fetchAll(
            "SELECT {$id} AS id, MAX({$name}) AS name, COALESCE(SUM(" . self::PCS . "), 0) AS pcs,
                    COALESCE(SUM(" . self::SALE . '), 0) AS sales, COALESCE(SUM(' . self::COSTED . '), 0) AS costed,
                    COALESCE(SUM(' . self::PROFIT . "), 0) AS profit {$sql} GROUP BY id ORDER BY sales DESC",
            $args
        );

        return array_map(static fn(array $r): array => [
            'id' => (int) $r['id'],
            'name' => (string) ($r['name'] ?? ''),
            'pcs' => (int) $r['pcs'],
            'sales' => (float) $r['sales'],
            'profit' => (float) $r['profit'],
            'margin' => (float) $r['costed'] > 0 ? round((float) $r['profit'] / (float) $r['costed'] * 100, 1) : 0.0,
        ], $rows);
    }

    /**
     * Costs that come off gross profit. Whole-business figures; only the date range applies.
     *
     * @return array{expense:float, salary:float, damage:float, missing:float, gap:float, fee:float}
     */
    public static function deductions(int $partnerId, string $from, string $to, array $f = []): array
    {
        $db = Database::getInstance();
        $args = [$partnerId, $from, $to];
        $settled = "SELECT id FROM trips WHERE partner_id = ? AND status = 'settled' AND trip_date BETWEEN ? AND ?";

        $expense = $db->fetch("SELECT COALESCE(SUM(amount), 0) AS v FROM trip_expenses WHERE trip_id IN ({$settled})", $args);
        $salary = $db->fetch('SELECT COALESCE(SUM(amount), 0) AS v FROM dsr_salary_payments WHERE partner_id = ? AND paid_on BETWEEN ? AND ?', $args);
        $damage = $db->fetch(
            "SELECT COALESCE(SUM(GREATEST(IF(s.missing_cost IS NULL, COALESCE(s.partner_damage_amount, d.shop, 0), COALESCE(d.shop, 0) - s.damage_charge) - COALESCE(c.claim, 0), 0)), 0) AS v,
                    COALESCE(SUM(s.missing_cost - s.missing_charge), 0) AS missing
             FROM trips t
             LEFT JOIN trip_settlements s ON s.trip_id = t.id
             LEFT JOIN (SELECT trip_id, SUM(amount) AS shop FROM delivery_damages GROUP BY trip_id) d ON d.trip_id = t.id
             LEFT JOIN (SELECT ref_id, SUM(credit) AS claim FROM company_ledger WHERE ref_type = 'damage_claim' GROUP BY ref_id) c ON c.ref_id = t.id
             WHERE t.partner_id = ? AND t.status = 'settled' AND t.trip_date BETWEEN ? AND ?",
            $args
        );
        $fee = $db->fetch(
            "SELECT COALESCE(SUM(o.platform_fee_amount), 0) AS v FROM orders o LEFT JOIN trips t ON t.id = o.trip_id
             WHERE o.partner_id = ? AND " . self::dateOf($f) . " BETWEEN ? AND ? AND o.status IN ('delivered', 'due', 'partial')",
            $args
        );

        // cash shorts the partner took as his own loss when closing the day
        $gap = $db->fetch("SELECT COALESCE(SUM(-COALESCE(short_amount, gap_amount)), 0) AS v FROM day_closings WHERE partner_id = ? AND gap_fix = 'loss' AND close_date BETWEEN ? AND ?", $args);

        return [
            'expense' => (float) $expense['v'],
            'salary' => (float) $salary['v'],
            'damage' => (float) $damage['v'],
            'missing' => (float) $damage['missing'],
            'gap' => (float) $gap['v'],
            'fee' => (float) $fee['v'],
        ];
    }

    /**
     * Current stock value and the products needing attention (not tied to the date range).
     *
     * @return array{value:float, expiring:list<array<string,mixed>>, low:list<array<string,mixed>>}
     */
    public static function stock(int $partnerId, array $f): array
    {
        $db = Database::getInstance();
        $where = 'p.partner_id = ? AND p.deleted_at IS NULL';
        $args = [$partnerId];
        foreach (['company' => 'p.company_id', 'category' => 'p.category_id', 'product' => 'p.id'] as $key => $column) {
            if ($f[$key] !== null) {
                $where .= " AND {$column} = ?";
                $args[] = $f[$key];
            }
        }
        $lots = "FROM lot_items li JOIN products p ON p.id = li.product_id WHERE li.remaining_pcs > 0 AND {$where}";

        $value = $db->fetch("SELECT COALESCE(SUM(li.remaining_pcs * li.company_price_per_pc), 0) AS v {$lots}", $args);
        $expiring = $db->fetchAll(
            "SELECT p.id, p.name, MIN(li.expire_date) AS expire_date, SUM(li.remaining_pcs) AS pcs {$lots}
             AND li.expire_date <= DATE_ADD(CURDATE(), INTERVAL 30 DAY) GROUP BY p.id, p.name ORDER BY expire_date LIMIT 8",
            $args
        );
        // Under 7 days of cover at the last 30 days' selling speed
        $low = $db->fetchAll(
            "SELECT p.id, p.name, p.stock_pcs, p.stock_pcs / (s.pcs / 30) AS days
             FROM products p
             JOIN (SELECT oi.product_id, SUM(oi.delivered_pcs) AS pcs FROM order_items oi JOIN orders o ON o.id = oi.order_id
                   WHERE o.partner_id = ? AND o.status <> 'cancelled' AND o.order_date > DATE_SUB(CURDATE(), INTERVAL 30 DAY)
                   GROUP BY oi.product_id HAVING pcs > 0) s ON s.product_id = p.id
             WHERE {$where} AND p.status = 'active' AND p.stock_pcs / (s.pcs / 30) < 7 ORDER BY days LIMIT 8",
            array_merge([$partnerId], $args)
        );

        return ['value' => (float) $value['v'], 'expiring' => $expiring, 'low' => $low];
    }

    /** @return array{srs:list<array{id:int,name:string}>, dsrs:list<array{id:int,name:string}>, products:list<array{id:int,name:string}>} */
    public static function filterOptions(int $partnerId): array
    {
        $db = Database::getInstance();
        $list = static fn(string $table): array => array_map(
            static fn(array $r): array => ['id' => (int) $r['id'], 'name' => (string) $r['name']],
            $db->fetchAll("SELECT id, name FROM {$table} WHERE partner_id = ? AND deleted_at IS NULL ORDER BY name", [$partnerId])
        );

        return ['srs' => $list('salesmen'), 'dsrs' => $list('delivery_men'), 'products' => $list('products')];
    }
}
