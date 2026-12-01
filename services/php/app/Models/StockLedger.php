<?php

declare(strict_types=1);

namespace App\Models;

use Core\Database;

/**
 * One product's warehouse stock book: every movement that changed products.stock_pcs, oldest first,
 * with the running balance. Movements: lot received (+), van dispatched (−), van returns at
 * settlement (+), goods taken back from a due shop (+). Damage the DM brought back is shown for
 * reference only — it never enters sellable stock.
 */
final class StockLedger
{
    private const SOURCE_BN = ['company' => 'কোম্পানি থেকে', 'dealer' => 'ডিলার থেকে', 'hub' => 'হাব থেকে'];

    /** @return array{product: array<string, mixed>, rows: list<array<string, mixed>>, opening: int, totals: array<string, int>} */
    public static function forProduct(int $partnerId, int $productId): array
    {
        $db = Database::getInstance();
        $p = Product::findOrFail($partnerId, $productId);
        $events = [];

        foreach ($db->fetchAll(
            'SELECT l.received_date, l.created_at, l.lot_code, l.source, li.qty_pcs
             FROM lot_items li JOIN lots l ON l.id = li.lot_id WHERE l.partner_id = ? AND li.product_id = ?',
            [$partnerId, $productId]
        ) as $r) {
            $events[] = ['at' => $r['received_date'] . ' ' . substr((string) $r['created_at'], 11), 'date' => $r['received_date'],
                'text' => 'লট এলো · ' . $r['lot_code'] . ' · ' . (self::SOURCE_BN[$r['source'] ?? 'company'] ?? 'কোম্পানি থেকে'),
                'in' => (int) $r['qty_pcs'], 'out' => 0, 'ret' => 0, 'dmg' => 0];
        }

        foreach ($db->fetchAll(
            "SELECT t.id, t.trip_code, t.trip_date, t.dispatched_at, t.settled_at, t.status, dm.name AS dsr,
                    v.dispatched_pcs, v.returned_pcs,
                    (SELECT COALESCE(SUM(d.qty_pcs), 0) FROM delivery_damages d WHERE d.trip_id = t.id AND d.product_id = v.product_id) AS dmg
             FROM trip_van_stocks v JOIN trips t ON t.id = v.trip_id JOIN delivery_men dm ON dm.id = t.dsr_id
             WHERE t.partner_id = ? AND v.product_id = ? AND t.status <> 'pending'",
            [$partnerId, $productId]
        ) as $r) {
            if ((int) $r['dispatched_pcs'] > 0) {
                $at = (string) ($r['dispatched_at'] ?: $r['trip_date'] . ' 00:00:00');
                $events[] = ['at' => $at, 'date' => substr($at, 0, 10), 'text' => 'ভ্যানে গেল · ' . $r['trip_code'] . ' · ' . $r['dsr'],
                    'in' => 0, 'out' => (int) $r['dispatched_pcs'], 'ret' => 0, 'dmg' => 0];
            }
            if ($r['status'] === 'settled' && ((int) $r['returned_pcs'] > 0 || (int) $r['dmg'] > 0)) {
                $at = (string) ($r['settled_at'] ?: $r['trip_date'] . ' 23:59:59');
                $events[] = ['at' => $at, 'date' => substr($at, 0, 10), 'text' => 'ভ্যান ফিরল · ' . $r['trip_code'] . ' · ' . $r['dsr'],
                    'in' => 0, 'out' => 0, 'ret' => (int) $r['returned_pcs'], 'dmg' => (int) $r['dmg']];
            }
        }

        // Sold straight from the godown (ready sale)
        foreach ($db->fetchAll(
            'SELECT rs.sale_code, rs.customer_name, rs.created_at, SUM(a.pcs) AS pcs
             FROM ready_sale_allocations a JOIN ready_sales rs ON rs.id = a.ready_sale_id
             WHERE rs.partner_id = ? AND a.product_id = ? GROUP BY rs.id',
            [$partnerId, $productId]
        ) as $r) {
            $events[] = ['at' => $r['created_at'], 'date' => substr((string) $r['created_at'], 0, 10),
                'text' => 'রেডি সেল · ' . $r['sale_code'] . ' · ' . $r['customer_name'], 'in' => 0, 'out' => 0, 'rs' => (int) $r['pcs'], 'ret' => 0, 'dmg' => 0];
        }

        foreach ($db->fetchAll(
            "SELECT e.created_at, e.detail_json, o.order_code, r.name AS shop
             FROM due_entries e JOIN orders o ON o.id = e.order_id JOIN retailers r ON r.id = o.retailer_id
             WHERE e.partner_id = ? AND e.kind = 'return'",
            [$partnerId]
        ) as $r) {
            $pcs = (int) ((json_decode((string) $r['detail_json'], true)['items'] ?? [])[$productId] ?? 0);
            if ($pcs > 0) {
                $events[] = ['at' => $r['created_at'], 'date' => substr((string) $r['created_at'], 0, 10),
                    'text' => 'বাকির দোকান থেকে মাল ফেরত · ' . $r['shop'], 'in' => 0, 'out' => 0, 'ret' => $pcs, 'dmg' => 0];
            }
        }

        usort($events, static fn(array $a, array $b): int => strcmp($a['at'], $b['at']));

        // Stock that existed before any recorded movement (older data) becomes the opening balance.
        $net = array_sum(array_map(static fn(array $e): int => $e['in'] + $e['ret'] - $e['out'] - ($e['rs'] ?? 0), $events));
        $opening = (int) $p['stock_pcs'] - $net;
        $bal = $opening;
        $totals = ['in' => 0, 'out' => 0, 'rs' => 0, 'ret' => 0, 'dmg' => 0];
        foreach ($events as &$e) {
            $e['rs'] ??= 0;
            $bal += $e['in'] + $e['ret'] - $e['out'] - $e['rs'];
            $e['bal'] = $bal;
            foreach ($totals as $k => $_) {
                $totals[$k] += $e[$k];
            }
        }
        unset($e);

        return ['product' => $p, 'rows' => $events, 'opening' => $opening, 'totals' => $totals];
    }
}
