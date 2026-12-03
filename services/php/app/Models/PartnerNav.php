<?php

declare(strict_types=1);

namespace App\Models;

use Core\Database;

/** Sidebar data: today's three steps (load → van settle → close) and menu badges. */
final class PartnerNav
{
    /** @return array{trips:int, dispatched:int, unsettled:int, step:int, damage:int, dues:int} */
    public static function state(int $partnerId): array
    {
        $db = Database::getInstance();
        $t = $db->fetch(
            "SELECT SUM(trip_date = CURDATE()) AS trips,
                    SUM(trip_date = CURDATE() AND status <> 'pending') AS dispatched,
                    SUM(status IN ('dispatched', 'in_review')) AS unsettled
             FROM trips WHERE partner_id = ?",
            [$partnerId]
        ) ?? [];
        $trips = (int) ($t['trips'] ?? 0);
        $dispatched = (int) ($t['dispatched'] ?? 0);
        $unsettled = (int) ($t['unsettled'] ?? 0);
        $step = $trips === 0 || $dispatched < $trips ? 1 : ($unsettled > 0 ? 2 : 3);

        return [
            'trips' => $trips,
            'dispatched' => $dispatched,
            'unsettled' => $unsettled,
            'step' => $step,
            'damage' => Damage::pendingCount($partnerId),
            'requests' => $req = DueRequest::pendingCount($partnerId),
            'dues' => $req + count(array_filter(Due::all($partnerId), static fn(array $d): bool => $d['state'] === 'pending')),
        ];
    }
}
