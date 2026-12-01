<?php

declare(strict_types=1);

namespace App\Models;

use Core\Database;

/**
 * Damaged goods retailers returned to DSRs (delivery_damages), by day → trip → company → shop.
 * "Pending" = not yet credited to the company ledger (happens when the trip settlement is approved).
 */
final class Damage
{
    private static function db(): Database
    {
        return Database::getInstance();
    }

    /** @return list<array{id:int, name:string}> companies that have any damage */
    public static function companies(int $partnerId): array
    {
        return array_map(static fn(array $r): array => ['id' => (int) $r['id'], 'name' => $r['name']], self::db()->fetchAll(
            'SELECT DISTINCT c.id, c.name FROM delivery_damages d JOIN trips t ON t.id = d.trip_id
             JOIN companies c ON c.id = d.company_id WHERE t.partner_id = ? ORDER BY c.name',
            [$partnerId]
        ));
    }

    /** @return list<array<string, mixed>> trips of that day, each with companies → shops */
    public static function day(int $partnerId, string $date, ?int $companyId): array
    {
        $rows = self::db()->fetchAll(
            'SELECT t.id AS trip_id, t.trip_code, t.zone, t.status, dm.name AS dsr, c.id AS company_id, c.name AS company,
                    r.name AS shop, SUM(d.amount) AS amount, SUM(d.qty_pcs) AS pcs, MIN(d.claimed_to_company) AS claimed
             FROM delivery_damages d
             JOIN trips t ON t.id = d.trip_id
             JOIN delivery_men dm ON dm.id = t.dsr_id
             JOIN companies c ON c.id = d.company_id
             JOIN retailers r ON r.id = d.retailer_id
             WHERE t.partner_id = ? AND t.trip_date = ?' . ($companyId ? ' AND d.company_id = ?' : '') . '
             GROUP BY t.id, t.trip_code, t.zone, t.status, dm.name, c.id, c.name, r.id, r.name
             ORDER BY t.trip_code, c.name, r.name',
            $companyId ? [$partnerId, $date, $companyId] : [$partnerId, $date]
        );

        $trips = [];
        foreach ($rows as $r) {
            $tid = (int) $r['trip_id'];
            $trips[$tid] ??= ['code' => $r['trip_code'], 'zone' => $r['zone'], 'dsr' => $r['dsr'], 'status' => $r['status'], 'amount' => 0.0, 'shops' => 0, 'companies' => []];
            $cid = (int) $r['company_id'];
            $trips[$tid]['companies'][$cid] ??= ['name' => $r['company'], 'amount' => 0.0, 'claimed' => true, 'shops' => []];
            $amt = round((float) $r['amount'], 2);
            $trips[$tid]['amount'] += $amt;
            $trips[$tid]['shops']++;
            $trips[$tid]['companies'][$cid]['amount'] += $amt;
            $trips[$tid]['companies'][$cid]['claimed'] = $trips[$tid]['companies'][$cid]['claimed'] && (int) $r['claimed'] === 1;
            $trips[$tid]['companies'][$cid]['shops'][] = ['name' => $r['shop'], 'amount' => $amt, 'pcs' => (int) $r['pcs']];
        }

        return array_values(array_map(static function (array $t): array {
            $t['companies'] = array_values($t['companies']);
            return $t;
        }, $trips));
    }

    /** @return list<array{company:string, amount:float, from:string}> damage not yet credited, per company */
    public static function pending(int $partnerId, ?int $companyId): array
    {
        return array_map(static fn(array $r): array => ['company' => $r['name'], 'amount' => round((float) $r['amt'], 2), 'from' => $r['since']], self::db()->fetchAll(
            'SELECT c.name, SUM(d.amount) AS amt, MIN(t.trip_date) AS since
             FROM delivery_damages d JOIN trips t ON t.id = d.trip_id JOIN companies c ON c.id = d.company_id
             WHERE t.partner_id = ? AND d.claimed_to_company = 0' . ($companyId ? ' AND d.company_id = ?' : '') . '
             GROUP BY c.id, c.name ORDER BY amt DESC',
            $companyId ? [$partnerId, $companyId] : [$partnerId]
        ));
    }

    /** Damage credited to companies this month. */
    public static function claimedThisMonth(int $partnerId, ?int $companyId): float
    {
        $r = self::db()->fetch(
            'SELECT COALESCE(SUM(d.amount), 0) AS amt FROM delivery_damages d JOIN trips t ON t.id = d.trip_id
             WHERE t.partner_id = ? AND d.claimed_to_company = 1 AND t.trip_date >= ?' . ($companyId ? ' AND d.company_id = ?' : ''),
            $companyId ? [$partnerId, date('Y-m-01'), $companyId] : [$partnerId, date('Y-m-01')]
        );

        return round((float) ($r['amt'] ?? 0), 2);
    }

    /** Rows still waiting to be credited (sidebar badge). */
    public static function pendingCount(int $partnerId): int
    {
        return (int) (self::db()->fetch(
            'SELECT COUNT(DISTINCT d.trip_id) AS n FROM delivery_damages d JOIN trips t ON t.id = d.trip_id
             WHERE t.partner_id = ? AND d.claimed_to_company = 0',
            [$partnerId]
        )['n'] ?? 0);
    }
}
