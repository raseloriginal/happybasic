<?php

declare(strict_types=1);

namespace App\Models;

use App\Support\ApiUrl;
use App\Support\HttpError;
use App\Support\Phone;
use Core\Auth;
use Core\Database;

/** Retail shops, shared by every SR of the same partner. */
final class Retailer
{
    private static function db(): Database
    {
        return Database::getInstance();
    }

    /** Retailers are global: every partner sees every active shop ($partnerId is kept only for the callers' sake). @return list<array<string, mixed>> */
    public static function forPartner(int $partnerId): array
    {
        $rows = self::db()->fetchAll(
            "SELECT r.*,
                (SELECT CONCAT(o.order_sr_total, '|', o.order_date) FROM orders o
                 WHERE o.retailer_id = r.id AND o.status <> 'cancelled' ORDER BY o.order_date DESC, o.id DESC LIMIT 1) AS last_order
             FROM retailers r WHERE r.status = 'active' ORDER BY r.name"
        );

        return array_map([self::class, 'present'], $rows);
    }

    /** Lightweight list for SR map & Banglish search (optionally nearest N around GPS). @return list<array<string, mixed>> */
    public static function forSrMap(int $partnerId, ?float $lat = null, ?float $lng = null, ?int $limit = null): array
    {
        if ($lat !== null && $lng !== null && $limit !== null && $limit > 0) {
            $rows = self::db()->fetchAll(
                "SELECT id, partner_id, created_by_sr_id, name, owner_name, photo_path, phone, address, lat, lng, due_balance
                 FROM retailers
                 WHERE status = 'active'
                 ORDER BY ((lat - ?) * (lat - ?) + (lng - ?) * (lng - ?)) ASC, id DESC
                 LIMIT {$limit}",
                [$lat, $lat, $lng, $lng]
            );
        } else {
            $rows = self::db()->fetchAll(
                "SELECT id, partner_id, created_by_sr_id, name, owner_name, photo_path, phone, address, lat, lng, due_balance
                 FROM retailers
                 WHERE status = 'active'
                 ORDER BY id DESC"
            );
        }

        return array_map([self::class, 'mapRow'], $rows);
    }

    /** One shop as the SR / DSR apps see it. */
    public static function mapRow(array $r): array
    {
        return [
            'id' => (int) $r['id'],
            'name' => $r['name'],
            'owner_name' => (string) ($r['owner_name'] ?? ''),
            'photo' => ApiUrl::abs($r['photo_path'] ?? null),
            'phone' => $r['phone'] ? Phone::format($r['phone']) : '',
            'address' => $r['address'],
            'lat' => (float) $r['lat'],
            'lng' => (float) $r['lng'],
            'sr_id' => isset($r['created_by_sr_id']) ? (int) $r['created_by_sr_id'] : null,
            'due' => (float) $r['due_balance'],
        ];
    }

    /** @param array<string, mixed> $r */
    public static function present(array $r): array
    {
        $last = 'No orders yet';
        if (!empty($r['last_order'])) {
            [$amount, $date] = explode('|', (string) $r['last_order']);
            $days = (int) floor((strtotime(date('Y-m-d')) - strtotime($date)) / 86400);
            $when = match (true) {
                $days <= 0 => 'Today',
                $days === 1 => 'Yesterday',
                default => "{$days}d ago",
            };
            $last = '৳ ' . number_format((float) $amount) . ' · ' . $when;
        }

        return [
            'id' => (int) $r['id'],
            'name' => $r['name'],
            'phone' => $r['phone'] ? Phone::format($r['phone']) : '',
            'address' => $r['address'],
            'lat' => (float) $r['lat'],
            'lng' => (float) $r['lng'],
            'sr_id' => isset($r['created_by_sr_id']) ? (int) $r['created_by_sr_id'] : null,
            'due' => (float) $r['due_balance'],
            'last_order' => $last,
        ];
    }

    /** @return array<string, mixed> */
    public static function findForPartner(int $partnerId, int $id): array
    {
        $row = self::db()->fetch("SELECT * FROM retailers WHERE id = ? AND status = 'active'", [$id]);
        if ($row === null) {
            throw new HttpError('Retailer not found.', 404);
        }

        return $row;
    }

    /**
     * Retailer panel login = phone + password (the phone itself). Creates the account the first time an active
     * shop with this phone signs in; does nothing when the phone belongs to no shop or already has an account.
     */
    /** Comparable form of a phone typed in any format: valid BD numbers → 01XXXXXXXXX, otherwise digits only. */
    public static function phoneKey(string $input): string
    {
        return Phone::normalize($input) ?? (preg_replace('/\D+/', '', $input) ?? '');
    }

    /** The phone exactly as stored on an active shop that matches what the retailer typed (any format), or null. */
    public static function loginPhone(string $input): ?string
    {
        $key = self::phoneKey($input);
        if (strlen($key) < 5) {
            return null;
        }
        foreach (self::db()->fetchAll("SELECT DISTINCT phone FROM retailers WHERE phone LIKE ? AND status = 'active'", ['%' . substr($key, -5) . '%']) as $r) {
            if (self::phoneKey((string) $r['phone']) === $key) {
                return (string) $r['phone'];
            }
        }

        return null;
    }

    public static function ensureAccount(string $phone): void
    {
        $shop = self::db()->fetch("SELECT name FROM retailers WHERE phone = ? AND status = 'active' ORDER BY id DESC LIMIT 1", [$phone]);
        $exists = self::db()->fetch('SELECT id FROM users WHERE phone = ? LIMIT 1', [$phone]);
        if ($shop !== null && $exists === null) {
            User::createAccount((string) $shop['name'], $phone, self::phoneKey($phone), 'retailer', 'active');
        }
    }

    /** @param array{name:string, phone:?string, address:string, lat:float, lng:float} $d */
    /**
     * SR edits a shop from the app (name, owner, phone, address, location, photo). Shops are global, so this
     * changes the shop for every partner. When the phone changes, the shop's app account moves to the new
     * number (password = the new number), unless another shop still uses the old one or the new number
     * already has an account.
     */
    public static function updateBySr(int $id, array $d): array
    {
        $row = self::db()->fetch("SELECT * FROM retailers WHERE id = ? AND status = 'active'", [$id]);
        if ($row === null) {
            throw new HttpError('দোকানটি পাওয়া যায়নি।', 404);
        }
        if (abs($d['lat']) > 90 || abs($d['lng']) > 180 || ($d['lat'] == 0.0 && $d['lng'] == 0.0)) {
            throw new HttpError('দোকানের লোকেশন দিন।', 422);
        }

        self::db()->transaction(function () use ($id, $d, $row): void {
            self::db()->execute(
                'UPDATE retailers SET name = ?, owner_name = ?, phone = ?, address = ?, lat = ?, lng = ?, photo_path = COALESCE(?, photo_path) WHERE id = ?',
                [$d['name'], $d['owner_name'], $d['phone'], $d['address'], $d['lat'], $d['lng'], $d['photo_path'], $id]
            );
            $old = (string) ($row['phone'] ?? '');
            if ($old !== '' && (string) $d['phone'] !== '' && self::phoneKey($old) !== self::phoneKey((string) $d['phone'])) {
                self::movePhone($old, $d['phone']);
            }
        });

        return self::mapRow(self::db()->fetch('SELECT * FROM retailers WHERE id = ?', [$id]));
    }

    private static function movePhone(string $old, string $new): void
    {
        if (self::db()->fetch("SELECT id FROM retailers WHERE phone = ? AND status = 'active' LIMIT 1", [$old]) !== null) {
            return; // another shop still signs in with the old number
        }
        $user = self::db()->fetch("SELECT id FROM users WHERE phone = ? AND role = 'retailer' AND deleted_at IS NULL LIMIT 1", [$old]);
        if ($user === null || self::db()->fetch('SELECT id FROM users WHERE phone = ? LIMIT 1', [$new]) !== null) {
            return;
        }
        self::db()->execute('UPDATE users SET phone = ?, password = ? WHERE id = ?', [$new, Auth::hashPassword(self::phoneKey($new)), $user['id']]);
    }

    public static function create(int $partnerId, ?int $srId, array $d): array
    {
        if (abs($d['lat']) > 90 || abs($d['lng']) > 180 || ($d['lat'] == 0.0 && $d['lng'] == 0.0)) {
            throw new HttpError('Retailer location is missing. Allow location access or place a pin on the map.', 422);
        }
        $dup = self::db()->fetch(
            "SELECT id FROM retailers WHERE name = ? AND status = 'active'
               AND ABS(lat - ?) < 0.0003 AND ABS(lng - ?) < 0.0003",
            [$d['name'], $d['lat'], $d['lng']]
        );
        if ($dup !== null) {
            throw new HttpError("\"{$d['name']}\" is already registered at this location.", 422);
        }

        self::db()->execute(
            'INSERT INTO retailers (partner_id, created_by_sr_id, name, owner_name, phone, address, lat, lng) VALUES (NULL, ?, ?, ?, ?, ?, ?, ?)',
            [$srId, $d['name'], $d['owner_name'] ?? null, $d['phone'], $d['address'], $d['lat'], $d['lng']]
        );

        return self::present(self::findForPartner($partnerId, (int) self::db()->lastInsertId()));
    }
}
