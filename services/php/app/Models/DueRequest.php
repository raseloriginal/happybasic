<?php

declare(strict_types=1);

namespace App\Models;

use App\Support\HttpError;
use Core\Database;

/**
 * Due asked from the road. When a DSR saves a shop with due (partial / nothing paid), a request goes to the partner.
 *  - approve → the due stands (due_approvals rows are written, so the dues page shows it as approved)
 *  - reject  → every order of that shop is cancelled, the goods count back into the van and the DSR must
 *              bring them back from the shop (and return any money taken for them); he confirms with "returned".
 * The DSR cannot hand in the trip while a request is waiting or rejected goods are not back.
 */
final class DueRequest
{
    /** The request the last saveStop created / changed (so the controller can notify the partner). */
    public static ?array $fresh = null;

    private static function db(): Database
    {
        return Database::getInstance();
    }

    /** Re-checks one stop after the DSR saved it. Call inside or after the stop transaction. */
    public static function sync(Database $db, array $trip, int $retailerId): void
    {
        self::$fresh = null;
        $s = $db->fetch(
            "SELECT COALESCE(SUM(delivered_sr_total - damage_amount), 0) AS bill, COALESCE(SUM(paid_amount), 0) AS paid, COALESCE(SUM(due_amount), 0) AS due
             FROM orders WHERE trip_id = ? AND retailer_id = ? AND is_ready_sale = 0 AND status <> 'cancelled'",
            [$trip['id'], $retailerId]
        );
        $due = round((float) $s['due'], 2);
        $row = $db->fetch('SELECT * FROM due_requests WHERE trip_id = ? AND retailer_id = ?', [$trip['id'], $retailerId]);
        $orderIds = array_column($db->fetchAll('SELECT id FROM orders WHERE trip_id = ? AND retailer_id = ? AND is_ready_sale = 0', [$trip['id'], $retailerId]), 'id');

        if ($due <= 0.004) {
            // fully paid / cancelled: nothing to approve (a rejected request stays until the goods are back)
            if ($row !== null && $row['status'] !== 'rejected') {
                $db->execute('DELETE FROM due_requests WHERE id = ?', [$row['id']]);
            }
            return;
        }
        if ($row !== null && $row['status'] === 'approved' && abs((float) $row['due'] - $due) < 0.01) {
            return; // same due as approved: nothing changes
        }
        // the due changed: an old answer no longer holds; the DSR must ask again with the button
        if ($orderIds !== []) {
            $db->execute('DELETE FROM due_approvals WHERE order_id IN (' . implode(',', array_map('intval', $orderIds)) . ')');
        }
        if ($row !== null) {
            $db->execute('DELETE FROM due_requests WHERE id = ?', [$row['id']]);
        }
    }

    /** DSR taps "বাকির অনুমোদন চান" on a shop that has due: the request goes to the partner. */
    public static function ask(array $dsr, int $retailerId): array
    {
        $trip = DsrDelivery::editableTrip((int) $dsr['id']);

        return self::db()->transaction(static function (Database $db) use ($trip, $retailerId): array {
            $s = $db->fetch(
                "SELECT COALESCE(SUM(delivered_sr_total - damage_amount), 0) AS bill, COALESCE(SUM(paid_amount), 0) AS paid, COALESCE(SUM(due_amount), 0) AS due
                 FROM orders WHERE trip_id = ? AND retailer_id = ? AND is_ready_sale = 0 AND status <> 'cancelled'",
                [$trip['id'], $retailerId]
            );
            $due = round((float) $s['due'], 2);
            if ($due <= 0.004) {
                throw new HttpError('এই দোকানে কোনো বাকি নেই।', 422);
            }
            $row = $db->fetch('SELECT * FROM due_requests WHERE trip_id = ? AND retailer_id = ? FOR UPDATE', [$trip['id'], $retailerId]);
            if ($row !== null && in_array($row['status'], ['pending', 'approved'], true) && abs((float) $row['due'] - $due) < 0.01) {
                throw new HttpError($row['status'] === 'pending' ? 'অনুরোধ আগেই পাঠানো হয়েছে — পার্টনারের উত্তরের অপেক্ষা করুন।' : 'এই বাকি আগেই অনুমোদন হয়েছে।', 422);
            }
            $db->execute(
                "INSERT INTO due_requests (partner_id, trip_id, retailer_id, bill, paid, due, status) VALUES (?, ?, ?, ?, ?, ?, 'pending')
                 ON DUPLICATE KEY UPDATE bill = VALUES(bill), paid = VALUES(paid), due = VALUES(due), status = 'pending', note = NULL,
                    decided_by = NULL, decided_at = NULL, returned_at = NULL, created_at = NOW()",
                [$trip['partner_id'], $trip['id'], $retailerId, round((float) $s['bill'], 2), round((float) $s['paid'], 2), $due]
            );

            return $db->fetch('SELECT * FROM due_requests WHERE trip_id = ? AND retailer_id = ?', [$trip['id'], $retailerId]);
        });
    }

    /** Stop was reset to "not delivered": the request goes away. */
    public static function forget(Database $db, int $tripId, int $retailerId): void
    {
        $db->execute('DELETE FROM due_requests WHERE trip_id = ? AND retailer_id = ?', [$tripId, $retailerId]);
    }

    /** @return array<int, array<string, mixed>> requests of a trip by retailer id (for the DSR app) */
    public static function forTrip(int $tripId): array
    {
        $out = [];
        foreach (self::db()->fetchAll('SELECT * FROM due_requests WHERE trip_id = ?', [$tripId]) as $r) {
            $out[(int) $r['retailer_id']] = [
                'id' => (int) $r['id'],
                'status' => $r['status'],
                'due' => (float) $r['due'],
                'paid' => (float) $r['paid'],
                'note' => $r['note'],
                'returned' => $r['returned_at'] !== null,
                'must_return' => $r['status'] === 'rejected' && $r['returned_at'] === null,
            ];
        }

        return $out;
    }

    /** Why the DSR cannot hand in the trip yet (empty = fine). */
    public static function blocker(int $tripId): ?string
    {
        $r = self::db()->fetch(
            "SELECT SUM(status = 'pending') AS waiting, SUM(status = 'rejected' AND returned_at IS NULL) AS back FROM due_requests WHERE trip_id = ?",
            [$tripId]
        );
        $notAsked = (int) self::db()->fetch(
            "SELECT COUNT(*) AS n FROM (SELECT o.retailer_id FROM orders o WHERE o.trip_id = ? AND o.is_ready_sale = 0 AND o.status <> 'cancelled'
                GROUP BY o.retailer_id HAVING SUM(o.due_amount) > 0.004) x
             WHERE NOT EXISTS (SELECT 1 FROM due_requests q WHERE q.trip_id = ? AND q.retailer_id = x.retailer_id)",
            [$tripId, $tripId]
        )['n'];
        if ($notAsked > 0) {
            return \App\Support\Bn::digits((string) $notAsked) . 'টি দোকানে বাকি আছে কিন্তু অনুমোদন চাওয়া হয়নি। দোকান খুলে "বাকির অনুমোদন চান" চাপুন।';
        }
        if ((int) ($r['waiting'] ?? 0) > 0) {
            return \App\Support\Bn::digits((string) (int) $r['waiting']) . 'টি দোকানের বাকি পার্টনারের অনুমোদনের অপেক্ষায়। অনুমোদন হলে তারপর হিসাব জমা দিন।';
        }
        if ((int) ($r['back'] ?? 0) > 0) {
            return \App\Support\Bn::digits((string) (int) $r['back']) . 'টি দোকানের বাকি বাতিল হয়েছে — মাল ফেরত এনে "মাল ফেরত এনেছি" চাপুন, তারপর হিসাব জমা দিন।';
        }

        return null;
    }

    public static function pendingCount(int $partnerId): int
    {
        return (int) self::db()->fetch("SELECT COUNT(*) AS n FROM due_requests WHERE partner_id = ? AND status = 'pending'", [$partnerId])['n'];
    }

    /** Requests for the partner: all waiting ones + today's decided ones. */
    public static function forPartner(int $partnerId): array
    {
        $db = self::db();
        $rows = $db->fetchAll(
            "SELECT q.*, r.name AS shop, r.owner_name, r.phone, r.address, t.trip_code, t.trip_date, dm.name AS dsr, dm.photo_path
             FROM due_requests q JOIN retailers r ON r.id = q.retailer_id JOIN trips t ON t.id = q.trip_id JOIN delivery_men dm ON dm.id = t.dsr_id
             WHERE q.partner_id = ? AND (q.status = 'pending' OR (q.status = 'rejected' AND q.returned_at IS NULL) OR q.decided_at >= CURDATE())
             ORDER BY q.status = 'pending' DESC, q.created_at DESC",
            [$partnerId]
        );
        if ($rows === []) {
            return [];
        }
        $set = Due::settings($partnerId);
        $old = [];
        foreach (Due::all($partnerId) as $d) {
            $old[$d['retailer_id']][] = $d;
        }
        $out = [];
        foreach ($rows as $q) {
            $rid = (int) $q['retailer_id'];
            $tid = (int) $q['trip_id'];
            $prev = 0.0;
            $oldest = 0;
            foreach ($old[$rid] ?? [] as $d) {
                if ($d['trip'] === $q['trip_code']) {
                    continue; // this delivery itself
                }
                $prev += $d['remaining'];
                $oldest = max($oldest, $d['age']);
            }
            $limitRow = $db->fetch('SELECT amount FROM due_limits WHERE partner_id = ? AND retailer_id = ?', [$partnerId, $rid]);
            $limit = $limitRow !== null ? (float) $limitRow['amount'] : (float) $set['limit'];
            $items = $db->fetchAll(
                "SELECT COALESCE(oi.product_name, p.name) AS name, oi.delivered_pcs AS pcs, COALESCE(oi.unit_type, p.unit_type) AS unit_type, p.qty_per_unit, oi.sr_rate_pc AS rate, c.name AS company, s.name AS sr
                 FROM orders o JOIN order_items oi ON oi.order_id = o.id JOIN products p ON p.id = oi.product_id
                 JOIN companies c ON c.id = o.company_id LEFT JOIN salesmen s ON s.id = o.sr_id
                 WHERE o.trip_id = ? AND o.retailer_id = ? AND o.is_ready_sale = 0 AND oi.delivered_pcs > 0 ORDER BY c.name, oi.id",
                [$tid, $rid]
            );
            $after = round($prev + (float) $q['due'], 2);
            $out[] = [
                'id' => (int) $q['id'],
                'status' => $q['status'],
                'shop' => $q['shop'], 'owner' => $q['owner_name'], 'phone' => $q['phone'], 'address' => $q['address'],
                'trip' => $q['trip_code'], 'dsr' => $q['dsr'],
                'bill' => (float) $q['bill'], 'paid' => (float) $q['paid'], 'due' => (float) $q['due'],
                'prev_due' => round($prev, 2), 'after' => $after, 'limit' => $limit, 'oldest' => $oldest,
                'over_limit' => $after > $limit + 0.004, 'too_old' => $oldest > (int) $set['days'],
                'srs' => array_values(array_unique(array_filter(array_column($items, 'sr')))),
                'items' => array_map(static fn(array $i): array => [
                    'name' => $i['name'], 'company' => $i['company'],
                    'qty' => Product::unitPcs((int) $i['pcs'], max(1, (int) $i['qty_per_unit']), (string) $i['unit_type']),
                    'amount' => round((int) $i['pcs'] * (float) $i['rate'], 2),
                ], $items),
                'note' => $q['note'],
                'requested_at' => $q['created_at'],
                'decided_at' => $q['decided_at'],
                'returned' => $q['returned_at'] !== null,
            ];
        }

        return $out;
    }

    private static function lockPending(Database $db, int $partnerId, int $id): array
    {
        $q = $db->fetch('SELECT q.*, t.status AS trip_status FROM due_requests q JOIN trips t ON t.id = q.trip_id WHERE q.id = ? AND q.partner_id = ? FOR UPDATE', [$id, $partnerId]);
        if ($q === null) {
            throw new HttpError('অনুরোধটি পাওয়া যায়নি।', 404);
        }
        if ($q['status'] !== 'pending') {
            throw new HttpError('এই অনুরোধের সিদ্ধান্ত আগেই হয়ে গেছে।', 422);
        }
        if ($q['trip_status'] !== 'dispatched') {
            throw new HttpError('এই ট্রিপের হিসাব আর খোলা নেই।', 422);
        }

        return $q;
    }

    /** Partner allows the due: it stands, and is already approved in the dues book. */
    public static function approve(int $partnerId, int $id, int $userId): array
    {
        return self::db()->transaction(static function (Database $db) use ($partnerId, $id, $userId): array {
            $q = self::lockPending($db, $partnerId, $id);
            foreach ($db->fetchAll(
                "SELECT id, due_amount FROM orders WHERE trip_id = ? AND retailer_id = ? AND is_ready_sale = 0 AND status <> 'cancelled' AND due_amount > 0.004",
                [$q['trip_id'], $q['retailer_id']]
            ) as $o) {
                $db->execute(
                    'INSERT INTO due_approvals (order_id, amount, approved_by) VALUES (?, ?, ?)
                     ON DUPLICATE KEY UPDATE amount = VALUES(amount), approved_by = VALUES(approved_by), approved_at = NOW()',
                    [$o['id'], $o['due_amount'], $userId]
                );
            }
            $db->execute("UPDATE due_requests SET status = 'approved', decided_by = ?, decided_at = NOW() WHERE id = ?", [$userId, $id]);

            return $q;
        });
    }

    /** Partner refuses the due: the whole delivery of that shop is cancelled and the goods must come back. */
    public static function reject(int $partnerId, int $id, int $userId, string $note): array
    {
        return self::db()->transaction(static function (Database $db) use ($partnerId, $id, $userId, $note): array {
            $q = self::lockPending($db, $partnerId, $id);
            DsrDelivery::cancelStopForDue($db, (int) $q['trip_id'], (int) $q['retailer_id'], $note);
            $db->execute(
                "UPDATE due_requests SET status = 'rejected', note = ?, decided_by = ?, decided_at = NOW(), returned_at = NULL WHERE id = ?",
                [$note !== '' ? mb_substr($note, 0, 255) : null, $userId, $id]
            );

            return $q;
        });
    }

    /** DSR confirms he brought the goods back from the shop. */
    public static function markReturned(array $dsr, int $retailerId): void
    {
        $trip = DsrDelivery::editableTrip((int) $dsr['id']);
        $ok = self::db()->execute(
            "UPDATE due_requests SET returned_at = NOW() WHERE trip_id = ? AND retailer_id = ? AND status = 'rejected' AND returned_at IS NULL",
            [$trip['id'], $retailerId]
        );
        if (!$ok || self::db()->fetch("SELECT id FROM due_requests WHERE trip_id = ? AND retailer_id = ? AND status = 'rejected' AND returned_at IS NOT NULL", [$trip['id'], $retailerId]) === null) {
            throw new HttpError('এই দোকানে ফেরত আনার মতো কিছু নেই।', 422);
        }
    }
}
