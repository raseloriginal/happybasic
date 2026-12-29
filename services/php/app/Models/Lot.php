<?php

declare(strict_types=1);

namespace App\Models;

use App\Support\HttpError;
use Core\Database;

/**
 * Stock received from a company. Quantities are entered in pieces and the company price is per piece.
 * Each lot_item is a FIFO layer (remaining_pcs is consumed oldest-first on trip dispatch).
 */
final class Lot
{
    /** Where the goods came from (design: কোম্পানি / ডিলার / হাব). */
    public const SOURCES = ['company', 'dealer', 'hub'];

    private static function db(): Database
    {
        return Database::getInstance();
    }

    /** @return list<array<string, mixed>> */
    public static function forPartner(int $partnerId, ?int $lotId = null): array
    {
        $lots = self::db()->fetchAll(
            'SELECT l.*, c.name AS company FROM lots l JOIN companies c ON c.id = l.company_id
             WHERE l.partner_id = ? AND (? IS NULL OR l.id = ?) ORDER BY l.received_date DESC, l.id DESC',
            [$partnerId, $lotId, $lotId]
        );
        if ($lots === []) {
            return [];
        }

        $ids = array_map(static fn(array $l): int => (int) $l['id'], $lots);
        $items = self::db()->fetchAll(
            'SELECT li.*, p.name AS product, p.unit_type, p.qty_per_unit FROM lot_items li
             JOIN products p ON p.id = li.product_id
             WHERE li.lot_id IN (' . implode(',', $ids) . ') ORDER BY li.id'
        );
        $byLot = [];
        foreach ($items as $it) {
            $byLot[(int) $it['lot_id']][] = $it;
        }

        // Goods that went out once keep the lot tied to a trip / sale, even when every piece came back
        $used = array_flip(array_map('intval', array_column(self::db()->fetchAll(
            'SELECT DISTINCT li.lot_id FROM lot_items li WHERE li.lot_id IN (' . implode(',', $ids) . ')
               AND (EXISTS (SELECT 1 FROM trip_stock_allocations a WHERE a.lot_item_id = li.id)
                 OR EXISTS (SELECT 1 FROM ready_sale_allocations r WHERE r.lot_item_id = li.id))'
        ), 'lot_id')));

        return array_map(static fn(array $l): array => self::present($l, $byLot[(int) $l['id']] ?? [], isset($used[(int) $l['id']])), $lots);
    }

    /**
     * @param array<string, mixed> $l
     * @param list<array<string, mixed>> $items
     */
    private static function present(array $l, array $items, bool $used): array
    {
        $rows = array_map(static fn(array $it): array => [
            'product' => $it['product'],
            'product_id' => (int) $it['product_id'],
            'unit_type' => $it['unit_type'],
            'qty_per_unit' => max(1, (int) $it['qty_per_unit']),
            'invoice_pcs' => $it['invoice_pcs'] !== null ? (int) $it['invoice_pcs'] : (int) $it['qty_pcs'],
            'batch_no' => $it['batch_no'],
            'pcs' => (int) $it['qty_pcs'],
            'qty' => Product::unitPcs((int) $it['qty_pcs'], (int) $it['qty_per_unit'], (string) $it['unit_type']),
            'remaining_pcs' => (int) $it['remaining_pcs'],
            'company_price' => (float) $it['company_price_per_pc'],
            'subtotal' => round((int) $it['qty_pcs'] * (float) $it['company_price_per_pc'], 2),
            'expire_date' => $it['expire_date'],
        ], $items);
        $expiries = array_column($rows, 'expire_date');
        sort($expiries);
        $untouched = array_reduce($items, static fn(bool $ok, array $it): bool => $ok && (int) $it['remaining_pcs'] === (int) $it['qty_pcs'], true);

        return [
            'id' => (int) $l['id'],
            'code' => $l['lot_code'],
            'company_id' => (int) $l['company_id'],
            'company' => $l['company'],
            'date' => $l['received_date'],
            'notes' => $l['notes'],
            'source' => $l['source'] ?? 'company',
            'challan_no' => $l['challan_no'] ?? null,
            'vehicle' => $l['vehicle'] ?? null,
            'received_by' => $l['received_by'] ?? null,
            'challan_photo' => !empty($l['challan_photo']) ? url((string) $l['challan_photo']) : null,
            'created_at' => $l['created_at'],
            'short_pcs' => array_sum(array_map(static fn(array $r): int => max(0, $r['invoice_pcs'] - $r['pcs']), $rows)),
            'items_count' => count($rows),
            'total_pcs' => array_sum(array_column($rows, 'pcs')),
            'total_value' => (float) $l['total_value'],
            'nearest_expiry' => $expiries[0] ?? null,
            'deletable' => $untouched && !$used,
            'rows' => $rows,
        ];
    }

    /**
     * @param array{company_id:int, received_date:string, notes:?string, items:list<array{product_id:int, pcs:int, price_pc:float, expire_date:string}>} $d
     * @return array<string, mixed>
     */
    public static function create(int $partnerId, array $d): array
    {
        if (!in_array($d['source'] ?? 'company', self::SOURCES, true)) {
            throw new HttpError('মাল কোথা থেকে এলো বাছুন।', 422);
        }
        if (!in_array((int) $d['company_id'], array_column(Product::companyOptions($partnerId, true), 'id'), true)) {
            throw new HttpError('এই কোম্পানি সেটিংসে বন্ধ করা আছে। আগে চালু করুন।', 422);
        }
        $products = self::checkItems($partnerId, (int) $d['company_id'], $d['received_date'], $d['items']);
        $total = round(array_sum(array_map(static fn(array $it): float => $it['pcs'] * $it['price_pc'], $d['items'])), 2);

        $lotId = self::db()->transaction(static function (Database $db) use ($partnerId, $d, $products, $total): int {
            $db->execute(
                'INSERT INTO lots (partner_id, company_id, lot_code, received_date, source, challan_no, vehicle, received_by, challan_photo, total_value, notes)
                 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                [$partnerId, $d['company_id'], 'TMP-' . bin2hex(random_bytes(8)), $d['received_date'], $d['source'] ?? 'company',
                    $d['challan_no'] ?? null, $d['vehicle'] ?? null, $d['received_by'] ?? null, $d['challan_photo'] ?? null, $total, $d['notes']]
            );
            $lotId = (int) $db->lastInsertId();
            $db->execute('UPDATE lots SET lot_code = ? WHERE id = ?', ['LOT-' . date('ymd', strtotime($d['received_date'])) . '-' . str_pad((string) $lotId, 4, '0', STR_PAD_LEFT), $lotId]);

            foreach ($d['items'] as $it) {
                $p = $products[$it['product_id']];
                $qpu = $p['qty_per_unit'];
                // Only the newest lot (by received date) sets the current buying / dealer price.
                $newer = $db->fetch(
                    'SELECT 1 FROM lot_items li JOIN lots l ON l.id = li.lot_id WHERE li.product_id = ? AND l.received_date > ? LIMIT 1',
                    [$it['product_id'], $d['received_date']]
                );

                $db->execute(
                    'INSERT INTO lot_items (lot_id, product_id, qty_units, qty_pcs, invoice_pcs, batch_no, remaining_pcs, company_price, company_price_per_pc, expire_date)
                     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                    [$lotId, $it['product_id'], intdiv($it['pcs'], $qpu), $it['pcs'], $it['invoice_pcs'] ?? null, $it['batch_no'] ?? null, $it['pcs'], round($it['price_pc'] * $qpu, 2), $it['price_pc'], $it['expire_date']]
                );

                if ($newer === null) {
                    $db->execute(
                        'UPDATE products SET stock_pcs = stock_pcs + ?, company_price = ? WHERE id = ?',
                        [$it['pcs'], $it['price_pc'], $it['product_id']]
                    );
                    Product::reprice($it['product_id']);
                } else {
                    $db->execute('UPDATE products SET stock_pcs = stock_pcs + ? WHERE id = ?', [$it['pcs'], $it['product_id']]);
                }
            }

            $db->execute(
                "INSERT INTO company_ledger (partner_id, company_id, ref_type, ref_id, debit, credit, note, entry_date)
                 VALUES (?, ?, 'lot_purchase', ?, ?, 0, ?, ?)",
                [$partnerId, $d['company_id'], $lotId, $total, 'Lot purchase', $d['received_date']]
            );

            return $lotId;
        });

        return self::find($partnerId, $lotId);
    }

    /**
     * Validates lot rows against the company's products.
     *
     * @param list<array{product_id:int, pcs:int, price_pc:float, expire_date:string}> $items
     * @return array<int, array<string, mixed>> products by id
     */
    private static function checkItems(int $partnerId, int $companyId, string $date, array $items): array
    {
        if (!in_array($companyId, array_column(Product::companyOptions($partnerId), 'id'), true)) {
            throw new HttpError('Please select one of your companies.', 422, ['company_id' => ['Invalid company.']]);
        }
        $products = [];
        foreach (Product::forPartner($partnerId, $companyId) as $p) {
            $products[$p['id']] = $p;
        }
        $seen = [];
        foreach ($items as $i => $it) {
            $p = $products[$it['product_id']] ?? null;
            $row = 'Row ' . ($i + 1) . ': ';
            if ($p === null) {
                throw new HttpError($row . 'select a product of the chosen company.', 422);
            }
            if (isset($seen[$it['product_id']])) {
                throw new HttpError($row . "\"{$p['name']}\" is added twice. Merge the rows.", 422);
            }
            $seen[$it['product_id']] = true;
            if ($it['pcs'] < 1) {
                throw new HttpError($row . 'quantity must be at least 1 piece.', 422);
            }
            if ($it['price_pc'] <= 0) {
                throw new HttpError($row . 'company price per piece must be greater than 0.', 422);
            }
            if ($it['expire_date'] < $date) {
                throw new HttpError($row . 'expire date cannot be before the lot date.', 422);
            }
        }

        return $products;
    }

    /** A product's current buying / dealer price = its newest lot's price (0 when it has no lot). */
    private static function refreshPrice(Database $db, int $productId): void
    {
        $last = $db->fetch(
            'SELECT li.company_price_per_pc FROM lot_items li JOIN lots l ON l.id = li.lot_id
             WHERE li.product_id = ? ORDER BY l.received_date DESC, li.id DESC LIMIT 1',
            [$productId]
        );
        if ($last === null) {
            return; // keep the price the partner typed on the product
        }
        $db->execute('UPDATE products SET company_price = ? WHERE id = ?', [(float) $last['company_price_per_pc'], $productId]);
        Product::reprice($productId);
    }

    /**
     * Edits a lot. Challan details can always change. Products, quantities, prices, expiry and the date
     * can change only while none of the lot's stock has left the warehouse (same rule as delete):
     * the old rows are taken back out of stock and the ledger, and the new rows go in.
     *
     * @param array{received_date:string, challan_no:?string, vehicle:?string, received_by:?string, challan_photo:?string, items:?list<array<string, mixed>>} $d
     */
    public static function update(int $partnerId, int $id, array $d): array
    {
        $lot = self::find($partnerId, $id);
        $header = [$d['challan_no'] ?? null, $d['vehicle'] ?? null, $d['received_by'] ?? null, $d['challan_photo'] ?? null];

        if (!$lot['deletable']) {
            if ($d['items'] !== null) {
                throw new HttpError('এই লটের মাল ভ্যানে চলে গেছে — এখন শুধু চালানের তথ্য বদলানো যাবে।', 422);
            }
            self::db()->execute(
                'UPDATE lots SET challan_no = ?, vehicle = ?, received_by = ?, challan_photo = COALESCE(?, challan_photo) WHERE id = ? AND partner_id = ?',
                [...$header, $id, $partnerId]
            );

            return self::find($partnerId, $id);
        }

        $items = $d['items'] ?? [];
        if ($items === []) {
            throw new HttpError('অন্তত একটি পণ্য রাখুন। পুরো লট বাদ দিতে “লট মুছুন” চাপুন।', 422);
        }
        $products = self::checkItems($partnerId, $lot['company_id'], $d['received_date'], $items);
        $total = round(array_sum(array_map(static fn(array $it): float => $it['pcs'] * $it['price_pc'], $items)), 2);

        self::db()->transaction(static function (Database $db) use ($partnerId, $id, $d, $items, $products, $total, $header, $lot): void {
            $old = $db->fetchAll('SELECT product_id, qty_pcs, remaining_pcs, invoice_pcs, batch_no FROM lot_items WHERE lot_id = ? FOR UPDATE', [$id]);
            foreach ($old as $o) {
                if ((int) $o['remaining_pcs'] !== (int) $o['qty_pcs']) {
                    throw new HttpError('এই লটের মাল এইমাত্র ভ্যানে গেছে — পেজ রিলোড করে আবার চেষ্টা করুন।', 409);
                }
            }
            foreach ($old as $o) {
                $db->execute('UPDATE products SET stock_pcs = GREATEST(stock_pcs - ?, 0) WHERE id = ?', [$o['qty_pcs'], $o['product_id']]);
            }
            $db->archiveDelete('lot_items', 'lot_id = ?', [$id]);

            $was = array_column($old, null, 'product_id');
            foreach ($items as $it) {
                $prev = $was[$it['product_id']] ?? null; // a form that does not send these keeps the old values
                $qpu = $products[$it['product_id']]['qty_per_unit'];
                $db->execute(
                    'INSERT INTO lot_items (lot_id, product_id, qty_units, qty_pcs, invoice_pcs, batch_no, remaining_pcs, company_price, company_price_per_pc, expire_date)
                     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                    [$id, $it['product_id'], intdiv($it['pcs'], $qpu), $it['pcs'], $it['invoice_pcs'] ?? $prev['invoice_pcs'] ?? null,
                        $it['batch_no'] ?? $prev['batch_no'] ?? null, $it['pcs'], round($it['price_pc'] * $qpu, 2), $it['price_pc'], $it['expire_date']]
                );
                $db->execute('UPDATE products SET stock_pcs = stock_pcs + ? WHERE id = ?', [$it['pcs'], $it['product_id']]);
            }

            $db->execute(
                'UPDATE lots SET received_date = ?, challan_no = ?, vehicle = ?, received_by = ?, challan_photo = COALESCE(?, challan_photo), total_value = ? WHERE id = ?',
                [$d['received_date'], ...$header, $total, $id]
            );
            $db->execute(
                "UPDATE company_ledger SET debit = ?, entry_date = ? WHERE partner_id = ? AND company_id = ? AND ref_type = 'lot_purchase' AND ref_id = ?",
                [$total, $d['received_date'], $partnerId, $lot['company_id'], $id]
            );

            $touched = array_unique(array_merge(array_column($old, 'product_id'), array_column($items, 'product_id')));
            foreach ($touched as $pid) {
                self::refreshPrice($db, (int) $pid);
            }
        });

        return self::find($partnerId, $id);
    }

    /** @return array<string, mixed> */
    public static function find(int $partnerId, int $id): array
    {
        return self::forPartner($partnerId, $id)[0] ?? throw new HttpError('Lot not found.', 404);
    }

    /** Removes a lot entered by mistake — only while none of its stock has been used. */
    public static function delete(int $partnerId, int $id): array
    {
        $lot = self::find($partnerId, $id);
        if (!$lot['deletable']) {
            throw new HttpError("{$lot['code']}-এর মাল একবার ভ্যানে বা বিক্রিতে গেছে, তাই লটটি মোছা যাবে না।", 422);
        }

        self::db()->transaction(static function (Database $db) use ($partnerId, $id): void {
            $items = $db->fetchAll('SELECT product_id, qty_pcs FROM lot_items WHERE lot_id = ?', [$id]);
            foreach ($items as $it) {
                $db->execute('UPDATE products SET stock_pcs = GREATEST(stock_pcs - ?, 0) WHERE id = ?', [$it['qty_pcs'], $it['product_id']]);
            }
            $db->archiveDelete('company_ledger', "partner_id = ? AND ref_type = 'lot_purchase' AND ref_id = ?", [$partnerId, $id]);
            $db->archiveDelete('lot_items', 'lot_id = ?', [$id]);
            $db->archiveDelete('lots', 'id = ?', [$id]);

            // Restore each product's current price from its newest remaining lot.
            foreach ($items as $it) {
                $last = $db->fetch(
                    'SELECT li.company_price_per_pc FROM lot_items li JOIN lots l ON l.id = li.lot_id
                     WHERE li.product_id = ? ORDER BY l.received_date DESC, li.id DESC LIMIT 1',
                    [$it['product_id']]
                );
                $price = $last !== null ? (float) $last['company_price_per_pc'] : 0.0;
                $db->execute('UPDATE products SET company_price = ? WHERE id = ?', [$price, $it['product_id']]);
                Product::reprice((int) $it['product_id']);
            }
        });

        return $lot;
    }
}
