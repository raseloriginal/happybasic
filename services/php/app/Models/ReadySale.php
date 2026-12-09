<?php

declare(strict_types=1);

namespace App\Models;

use App\Support\Bn;
use App\Support\HttpError;
use App\Support\Phone;
use Core\Database;

/**
 * Warehouse ready sale: the partner sells straight from the godown (no SR, no trip).
 * One ready_sales row = one invoice. It creates one delivered order per company (orders.ready_sale_id, trip_id NULL)
 * so the due book works as usual; stock leaves the lots FIFO and every layer is kept in ready_sale_allocations.
 * Cash paid is counted in that day's day-closing.
 */
final class ReadySale
{
    private static function db(): Database
    {
        return Database::getInstance();
    }

    /** Products that can be sold now (active, priced, stock not held for pending SR orders). */
    public static function products(int $partnerId): array
    {
        $on = array_column(Product::companyOptions($partnerId, true), 'id');
        $out = [];
        foreach (Product::forPartner($partnerId, null, true) as $p) {
            if (!in_array($p['company_id'], $on, true) || !$p['priced']) {
                continue;
            }
            $out[] = [
                'id' => $p['id'], 'name' => $p['name'], 'company_id' => $p['company_id'], 'company' => $p['company'],
                'unit_type' => $p['unit_type'], 'qty_per_unit' => $p['qty_per_unit'], 'rate' => $p['dealer_price_pc'],
                'available' => max(0, $p['available_pcs']), 'image' => $p['image'], 'code' => $p['code'], 'tint' => $p['tint'],
            ];
        }

        return $out;
    }

    /** Remaining due per shop for this partner. @return array<int, float> */
    public static function shopDues(int $partnerId): array
    {
        $due = [];
        foreach (Due::all($partnerId) as $r) {
            $due[$r['retailer_id']] = round(($due[$r['retailer_id']] ?? 0) + $r['remaining'], 2);
        }

        return $due;
    }

    /** Shop search (retailers are global). Empty query → shops this partner sold to most recently. */
    public static function shops(int $partnerId, string $q): array
    {
        $db = self::db();
        $q = trim($q);
        if ($q === '') {
            $rows = $db->fetchAll(
                "SELECT r.id, r.name, r.owner_name, r.phone, r.address, MAX(o.id) AS last
                 FROM orders o JOIN retailers r ON r.id = o.retailer_id
                 WHERE o.partner_id = ? AND r.status = 'active' GROUP BY r.id ORDER BY last DESC LIMIT 30",
                [$partnerId]
            );
        } else {
            $like = '%' . str_replace(['%', '_'], ['\%', '\_'], $q) . '%';
            $digits = preg_replace('/\D/', '', $q);
            $rows = $db->fetchAll(
                "SELECT r.id, r.name, r.owner_name, r.phone, r.address FROM retailers r
                 WHERE r.status = 'active' AND (r.name LIKE ? OR r.owner_name LIKE ? OR r.address LIKE ?" . ($digits !== '' && strlen($digits) >= 3 ? ' OR r.phone LIKE ?' : '') . ')
                 ORDER BY r.name LIMIT 30',
                $digits !== '' && strlen($digits) >= 3 ? [$like, $like, $like, '%' . $digits . '%'] : [$like, $like, $like]
            );
        }
        $dues = self::shopDues($partnerId);

        return array_map(static fn(array $r): array => [
            'id' => (int) $r['id'], 'name' => $r['name'], 'owner' => $r['owner_name'], 'phone' => $r['phone'],
            'address' => $r['address'], 'due' => $dues[(int) $r['id']] ?? 0.0,
        ], $rows);
    }

    /** Market chips for the new-shop form: the most used shop addresses of this partner. */
    public static function markets(int $partnerId): array
    {
        return array_column(self::db()->fetchAll(
            "SELECT r.address, COUNT(DISTINCT r.id) AS n FROM orders o JOIN retailers r ON r.id = o.retailer_id
             WHERE o.partner_id = ? AND r.address <> '' GROUP BY r.address ORDER BY n DESC LIMIT 6",
            [$partnerId]
        ), 'address');
    }

    /** New shop added at the godown: placed at the office location until an SR visits and fixes it. */
    public static function createShop(int $partnerId, array $d): array
    {
        $p = self::db()->fetch('SELECT office_lat, office_lng FROM partners WHERE id = ?', [$partnerId]);
        if ($p === null || $p['office_lat'] === null || $p['office_lng'] === null) {
            throw new HttpError('অফিসের লোকেশন সেট করা নেই। আগে হাজিরা পেজে অফিসের জায়গা ঠিক করুন।', 422);
        }
        $phone = null;
        if (trim((string) ($d['phone'] ?? '')) !== '') {
            $phone = Phone::normalize((string) $d['phone']);
            if ($phone === null) {
                throw new HttpError('সঠিক মোবাইল নম্বর দিন।', 422, ['phone' => ['সঠিক মোবাইল নম্বর দিন।']]);
            }
            $dup = self::db()->fetch('SELECT name FROM retailers WHERE phone = ? LIMIT 1', [$phone]);
            if ($dup !== null) {
                throw new HttpError("এই নম্বরে আগে থেকেই দোকান আছে: {$dup['name']}। খুঁজে বাছুন।", 422, ['phone' => ['নম্বর আগে থেকেই আছে।']]);
            }
        }
        self::db()->execute(
            'INSERT INTO retailers (partner_id, name, owner_name, phone, address, lat, lng) VALUES (NULL, ?, ?, ?, ?, ?, ?)',
            [trim((string) $d['name']), trim((string) ($d['owner'] ?? '')) ?: null, $phone, trim((string) $d['address']), $p['office_lat'], $p['office_lng']]
        );
        $id = (int) self::db()->lastInsertId();

        return ['id' => $id, 'name' => trim((string) $d['name']), 'owner' => trim((string) ($d['owner'] ?? '')) ?: null,
            'phone' => $phone, 'address' => trim((string) $d['address']), 'due' => 0.0];
    }

    /**
     * @param array{retailer_id:?int, customer_name:string, items:array<int, array{pcs:int, rate:float}>, paid:float} $d
     * @return array{id:int, code:string, total:float, paid:float, due:float}
     */
    public static function sell(int $partnerId, int $userId, array $d): array
    {
        $date = date('Y-m-d');
        if (DayClosing::lock($partnerId, $date) !== null) {
            throw new HttpError('আজকের দিন বন্ধ করা হয়েছে। বিক্রি করতে আগে ডে-ক্লোজিং থেকে দিন আবার খুলুন।', 422);
        }
        $catalog = array_column(self::products($partnerId), null, 'id');
        $byCompany = [];
        $total = 0.0;
        foreach ($d['items'] as $pid => $it) {
            $p = $catalog[$pid] ?? null;
            if ($p === null) {
                throw new HttpError('একটি পণ্য বিক্রির জন্য পাওয়া যায়নি। পেজ রিফ্রেশ করুন।', 422);
            }
            if ($it['pcs'] > $p['available']) {
                throw new HttpError("{$p['name']}: গুদামে বিক্রিযোগ্য আছে মাত্র " . Bn::digits((string) $p['available']) . " পিস।", 422);
            }
            if ($it['rate'] <= 0) {
                throw new HttpError("{$p['name']}: দাম ০-এর বেশি দিন।", 422);
            }
            $byCompany[$p['company_id']][] = ['p' => $p, 'pcs' => $it['pcs'], 'rate' => round($it['rate'], 4)];
            $total += $it['pcs'] * $it['rate'];
        }
        if ($byCompany === []) {
            throw new HttpError('অন্তত ১টি পণ্যের পরিমাণ দিন।', 422);
        }
        $total = round($total, 2);
        $paid = round($d['paid'], 2);
        if ($paid < 0 || $paid - $total > 0.004) {
            throw new HttpError('জমা ০ থেকে মোট টাকার মধ্যে হতে হবে।', 422);
        }
        $due = round($total - $paid, 2);
        if ($d['retailer_id'] === null && $due > 0.004) {
            throw new HttpError('বাসার জন্য বিক্রিতে বাকি রাখা যায় না — পুরো টাকা নিন অথবা দোকান বাছুন।', 422);
        }

        return self::db()->transaction(static function (Database $db) use ($partnerId, $userId, $d, $byCompany, $total, $paid, $due, $date): array {
            $name = $d['customer_name'];
            $phone = null;
            $prev = 0.0;
            if ($d['retailer_id'] !== null) {
                $r = $db->fetch("SELECT id, name, phone FROM retailers WHERE id = ? AND status = 'active' FOR UPDATE", [$d['retailer_id']]);
                if ($r === null) {
                    throw new HttpError('দোকান পাওয়া যায়নি।', 404);
                }
                $name = $r['name'];
                $phone = $r['phone'];
                $prev = self::shopDues($partnerId)[(int) $r['id']] ?? 0.0;
            }

            $db->execute(
                'INSERT INTO ready_sales (partner_id, sale_code, sale_date, retailer_id, customer_name, customer_phone, total, paid, due, prev_due, created_by)
                 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                [$partnerId, 'TMP-' . bin2hex(random_bytes(8)), $date, $d['retailer_id'], $name, $phone, $total, $paid, $due, $prev, $userId]
            );
            $saleId = (int) $db->lastInsertId();
            $code = 'GS-' . date('ymd') . '-' . str_pad((string) $saleId, 4, '0', STR_PAD_LEFT);
            $db->execute('UPDATE ready_sales SET sale_code = ? WHERE id = ?', [$code, $saleId]);

            $left = $paid;
            foreach ($byCompany as $companyId => $lines) {
                $base = 0.0;
                $sale = 0.0;
                foreach ($lines as $l) {
                    $base += $l['pcs'] * $l['p']['rate'];
                    $sale += $l['pcs'] * $l['rate'];
                }
                $base = round($base, 2);
                $sale = round($sale, 2);
                $pay = round(min($left, $sale), 2);
                $left = round($left - $pay, 2);
                $oDue = round($sale - $pay, 2);
                $rate = PlatformFee::rateAt($partnerId, (int) $companyId);
                $db->execute(
                    "INSERT INTO orders (order_code, partner_id, company_id, sr_id, retailer_id, retailer_name_snapshot, trip_id, ready_sale_id, order_date, is_ready_sale,
                        order_base_total, order_sr_total, order_oc, delivered_base_total, delivered_sr_total, delivery_oc, paid_amount, due_amount,
                        platform_fee_rate, platform_fee_amount, status, notes, delivered_at)
                     VALUES (?, ?, ?, NULL, ?, ?, NULL, ?, ?, 1, ?, ?, 0, ?, ?, 0, ?, ?, ?, ?, ?, 'Warehouse ready sale', NOW())",
                    [$code . '-' . $companyId, $partnerId, $companyId, $d['retailer_id'], $name, $saleId, $date, $base, $sale, $base, $sale,
                        $pay, $oDue, $rate, PlatformFee::amount($base, $rate), $oDue <= 0.004 ? 'delivered' : ($pay > 0 ? 'partial' : 'due')]
                );
                $oid = (int) $db->lastInsertId();
                $db->execute('UPDATE orders SET order_code = ? WHERE id = ?', ['GS-' . date('ymd') . '-' . str_pad((string) $oid, 5, '0', STR_PAD_LEFT), $oid]);

                foreach ($lines as $l) {
                    $p = $l['p'];
                    $db->execute(
                        'INSERT INTO order_items (order_id, product_id, ordered_pcs, delivered_pcs, base_rate_pc, sr_rate_pc, mrp_pc, product_name, unit_type)
                         VALUES (?, ?, ?, ?, ?, ?, (SELECT mrp FROM products WHERE id = ?), (SELECT name FROM products WHERE id = ?), (SELECT unit_type FROM products WHERE id = ?))',
                        [$oid, $p['id'], $l['pcs'], $l['pcs'], $p['rate'], $l['rate'], $p['id'], $p['id'], $p['id']]
                    );
                    $itemId = (int) $db->lastInsertId();
                    $cost = self::takeFifo($db, $saleId, $itemId, $p, $l['pcs']);
                    $db->execute('UPDATE order_items SET fifo_cost_total = ? WHERE id = ?', [$cost, $itemId]);
                }

                if ($oDue > 0.004) {
                    // The partner made this due himself, so it is approved straight away.
                    $db->execute('INSERT INTO due_approvals (order_id, amount, approved_by) VALUES (?, ?, ?)', [$oid, $oDue, $userId]);
                }
            }
            if ($due > 0.004) {
                $db->execute('UPDATE retailers SET due_balance = due_balance + ? WHERE id = ?', [$due, $d['retailer_id']]);
            }

            return ['id' => $saleId, 'code' => $code, 'total' => $total, 'paid' => $paid, 'due' => $due];
        });
    }

    /** Consumes lot layers oldest first. @return float FIFO cost of the line */
    private static function takeFifo(Database $db, int $saleId, int $itemId, array $p, int $need): float
    {
        $layers = $db->fetchAll(
            'SELECT li.id, li.remaining_pcs, li.company_price_per_pc FROM lot_items li JOIN lots l ON l.id = li.lot_id
             WHERE li.product_id = ? AND li.remaining_pcs > 0 ORDER BY l.received_date, li.id FOR UPDATE',
            [$p['id']]
        );
        $cost = 0.0;
        foreach ($layers as $layer) {
            if ($need < 1) {
                break;
            }
            $take = min($need, (int) $layer['remaining_pcs']);
            $db->execute('UPDATE lot_items SET remaining_pcs = remaining_pcs - ? WHERE id = ?', [$take, $layer['id']]);
            $db->execute(
                'INSERT INTO ready_sale_allocations (ready_sale_id, order_item_id, product_id, lot_item_id, pcs, cost_pc) VALUES (?, ?, ?, ?, ?, ?)',
                [$saleId, $itemId, $p['id'], $layer['id'], $take, $layer['company_price_per_pc']]
            );
            $cost += $take * (float) $layer['company_price_per_pc'];
            $need -= $take;
        }
        if ($need > 0) {
            throw new HttpError("{$p['name']}: লটে যথেষ্ট মাল নেই।", 422);
        }
        $taken = array_sum(array_column($db->fetchAll('SELECT pcs FROM ready_sale_allocations WHERE order_item_id = ?', [$itemId]), 'pcs'));
        if (!$db->execute('UPDATE products SET stock_pcs = stock_pcs - ? WHERE id = ? AND stock_pcs >= ?', [$taken, $p['id'], $taken])) {
            throw new HttpError("{$p['name']}: স্টক কম।", 422);
        }

        return round($cost, 2);
    }

    /** Invoice data (A4, office + customer copy). */
    public static function invoice(int $partnerId, int $id): array
    {
        $db = self::db();
        $s = $db->fetch(
            'SELECT rs.*, r.owner_name, r.address, u.name AS seller FROM ready_sales rs
             LEFT JOIN retailers r ON r.id = rs.retailer_id LEFT JOIN users u ON u.id = rs.created_by
             WHERE rs.id = ? AND rs.partner_id = ?',
            [$id, $partnerId]
        );
        if ($s === null) {
            throw new HttpError('ইনভয়েস পাওয়া যায়নি।', 404);
        }
        $items = $db->fetchAll(
            'SELECT COALESCE(oi.product_name, p.name) AS name, COALESCE(oi.unit_type, p.unit_type) AS unit_type, p.qty_per_unit, c.name AS company, oi.delivered_pcs AS pcs, oi.sr_rate_pc AS rate
             FROM orders o JOIN order_items oi ON oi.order_id = o.id JOIN products p ON p.id = oi.product_id JOIN companies c ON c.id = o.company_id
             WHERE o.ready_sale_id = ? ORDER BY c.name, oi.id',
            [$id]
        );

        return ['sale' => $s, 'items' => $items];
    }
}
