<?php

declare(strict_types=1);

namespace App\Models;

use Core\Database;

/** Warehouse stock per product: godown pcs + FIFO lot value, goods on vans, days of cover, expiry. */
final class Stock
{
    public const LOW_DAYS = 3;
    public const EXPIRY_DAYS = 30;

    private static function db(): Database
    {
        return Database::getInstance();
    }

    /** @return list<array<string, mixed>> one row per product */
    public static function products(int $partnerId): array
    {
        $db = self::db();
        $soon = date('Y-m-d', strtotime('+' . self::EXPIRY_DAYS . ' days'));
        $since = date('Y-m-d', strtotime('-7 days'));

        $lots = [];
        foreach ($db->fetchAll(
            'SELECT li.product_id, SUM(li.remaining_pcs * li.company_price_per_pc) AS val,
                    MIN(CASE WHEN li.remaining_pcs > 0 THEN li.expire_date END) AS exp,
                    SUM(CASE WHEN li.remaining_pcs > 0 AND li.expire_date <= ? THEN li.remaining_pcs * li.company_price_per_pc ELSE 0 END) AS exp_val
             FROM lot_items li JOIN lots l ON l.id = li.lot_id
             WHERE l.partner_id = ? GROUP BY li.product_id',
            [$soon, $partnerId]
        ) as $r) {
            $lots[(int) $r['product_id']] = $r;
        }

        // delivered_pcs already includes the ready-sale pieces
        $van = [];
        foreach ($db->fetchAll(
            "SELECT x.product_id, SUM(x.left_pcs) AS pcs, SUM(x.left_pcs * x.base_rate_pc) AS val
             FROM (SELECT v.product_id, v.base_rate_pc,
                          GREATEST(CAST(v.dispatched_pcs AS SIGNED) - v.delivered_pcs - v.returned_pcs, 0) AS left_pcs
                   FROM trip_van_stocks v JOIN trips t ON t.id = v.trip_id
                   WHERE t.partner_id = ? AND t.status IN ('dispatched', 'in_review')) x
             GROUP BY x.product_id",
            [$partnerId]
        ) as $r) {
            $van[(int) $r['product_id']] = $r;
        }

        $sold = [];
        foreach ($db->fetchAll(
            'SELECT v.product_id, SUM(v.delivered_pcs) AS pcs
             FROM trip_van_stocks v JOIN trips t ON t.id = v.trip_id
             WHERE t.partner_id = ? AND t.trip_date >= ? GROUP BY v.product_id',
            [$partnerId, $since]
        ) as $r) {
            $sold[(int) $r['product_id']] = (int) $r['pcs'];
        }

        $rows = $db->fetchAll(
            'SELECT p.id, p.name, p.unit_type, p.qty_per_unit, p.base_price, p.stock_pcs, p.status, c.id AS company_id, c.name AS company
             FROM products p JOIN companies c ON c.id = p.company_id
             WHERE p.partner_id = ? AND p.deleted_at IS NULL ORDER BY c.name, p.name',
            [$partnerId]
        );

        return array_map(static function (array $p) use ($lots, $van, $sold): array {
            $id = (int) $p['id'];
            $stock = (int) $p['stock_pcs'];
            $daily = ($sold[$id] ?? 0) / 7;
            $exp = $lots[$id]['exp'] ?? null;

            return [
                'id' => $id,
                'name' => $p['name'],
                'company_id' => (int) $p['company_id'],
                'company' => $p['company'],
                'unit_type' => $p['unit_type'],
                'qty_per_unit' => (int) $p['qty_per_unit'],
                'price' => (float) $p['base_price'],
                'active' => $p['status'] === 'active',
                'stock' => $stock,
                'value' => round((float) ($lots[$id]['val'] ?? 0), 2),
                'van' => (int) ($van[$id]['pcs'] ?? 0),
                'van_value' => round((float) ($van[$id]['val'] ?? 0), 2),
                'days_left' => $daily > 0 ? $stock / $daily : null,
                'low' => $daily > 0 && $stock < $daily * self::LOW_DAYS,
                'expiry' => $exp,
                'expiring' => $exp !== null && $exp <= date('Y-m-d', strtotime('+' . self::EXPIRY_DAYS . ' days')),
                'exp_value' => round((float) ($lots[$id]['exp_val'] ?? 0), 2),
            ];
        }, $rows);
    }

    /** Trips whose goods are still on a van. */
    public static function vanTrips(int $partnerId): int
    {
        return (int) (self::db()->fetch(
            "SELECT COUNT(*) AS n FROM trips WHERE partner_id = ? AND status IN ('dispatched', 'in_review')",
            [$partnerId]
        )['n'] ?? 0);
    }
}
