<?php

declare(strict_types=1);

namespace App\Controllers\Api;

use App\Controllers\Partner\PartnerController;
use App\Models\CompanyLedger;
use App\Models\DayClosing;
use App\Models\DsrMonitor;
use App\Models\Due;
use App\Models\DueRequest;
use App\Models\Lot;
use App\Models\Order;
use App\Models\Product;
use App\Models\ReadySale;
use App\Models\StockLedger;
use App\Models\Trip;
use App\Models\TripSettlement;
use App\Support\HttpError;
use Core\Database;
use Core\Request;
use Core\Response;

/**
 * Partner app reads: the data the web panel renders as pages, as JSON. Writes are the web panel's
 * own JSON actions, mounted under /api/v1/partner by routes/api.php.
 */
final class PartnerApiController extends PartnerController
{
    private static function db(): Database
    {
        return Database::getInstance();
    }

    public function home(): Response
    {
        return $this->action(function (): array {
            $pid = $this->partnerId();
            $t = self::db()->fetch(
                "SELECT SUM(status = 'pending') AS pending, SUM(status = 'in_review') AS review FROM trips WHERE partner_id = ?",
                [$pid]
            );

            return [
                'name' => $this->partner()['name'],
                'today' => date('Y-m-d'),
                'trips_pending' => (int) ($t['pending'] ?? 0),
                'settlements_waiting' => (int) ($t['review'] ?? 0),
                'due_requests' => DueRequest::pendingCount($pid),
            ];
        });
    }

    /** Today's and later trips + any older one not sent out yet, in the order they were made ("মার্কেট 1, 2…"). */
    public function trips(): Response
    {
        return $this->action(function (): array {
            $pid = $this->partnerId();
            $ids = array_column(self::db()->fetchAll(
                "SELECT id FROM trips WHERE partner_id = ? AND (trip_date >= ? OR status = 'pending') ORDER BY trip_date, id",
                [$pid, date('Y-m-d')]
            ), 'id');

            return ['today' => date('Y-m-d'), 'trips' => array_map(static fn($id): array => Trip::detail($pid, (int) $id), $ids)];
        });
    }

    /** Ticks every product of the loading list. */
    public function checkAll(int $id): Response
    {
        return $this->action(function () use ($id): array {
            $trip = Trip::detail($this->partnerId(), $id);
            foreach ($trip['items'] as $it) {
                if (!$it['checked']) {
                    $trip = Trip::updateItem($this->partnerId(), $id, $it['product_id'], null, true);
                }
            }

            return ['message' => 'সব পণ্য টিক দেওয়া হলো', 'trip' => $trip];
        });
    }

    /** @return list<array{key:string, label:string}> */
    private static function expenseTypes(): array
    {
        $out = [];
        foreach (TripSettlement::PARTNER_EXPENSES as $key => $v) {
            $out[] = ['key' => $key, 'label' => $v[1]];
        }

        return $out;
    }

    /** Today: every open van + those settled today. A past day: that day's vans. */
    public function settlements(Request $request): Response
    {
        return $this->action(function () use ($request): array {
            $today = date('Y-m-d');
            $date = min($this->dateQuery($request, 'date'), $today);
            $rows = TripSettlement::forPartner($this->partnerId(), $date, $date);
            if ($date !== $today) {
                $rows = array_values(array_filter($rows, static fn(array $s): bool => $s['trip']['date'] === $date));
            }

            return ['date' => $date, 'settlements' => $rows, 'expense_types' => self::expenseTypes()];
        });
    }

    public function dayClosing(Request $request): Response
    {
        return $this->action(function () use ($request): array {
            $date = min($this->dateQuery($request, 'date'), date('Y-m-d'));

            return [
                'date' => $date,
                'closing' => DayClosing::forDate($this->partnerId(), $date),
                'lock' => DayClosing::lock($this->partnerId(), $date),
                'open_trips' => self::db()->fetchAll(
                    "SELECT t.id, t.trip_code AS code, t.status, dm.name AS dsr FROM trips t JOIN delivery_men dm ON dm.id = t.dsr_id
                     WHERE t.partner_id = ? AND t.trip_date = ? AND t.status IN ('pending', 'dispatched', 'in_review') ORDER BY t.id",
                    [$this->partnerId(), $date]
                ),
            ];
        });
    }

    public function orders(Request $request): Response
    {
        return $this->action(function () use ($request): array {
            $from = $this->dateQuery($request, 'from');
            $to = $this->dateQuery($request, 'to', $from);
            if ($to < $from) {
                [$from, $to] = [$to, $from];
            }
            if ((strtotime($to) - strtotime($from)) / 86400 > 31) {
                throw new HttpError('একবারে সর্বোচ্চ 31 দিনের মেমো দেখা যাবে।', 422);
            }

            return [
                'from' => $from,
                'to' => $to,
                'orders' => Order::forPartner($this->partnerId(), ['from' => $from, 'to' => $to]),
                'srs' => array_map(static fn(array $s): array => ['id' => (int) $s['id'], 'name' => $s['name'], 'company' => $s['company']], self::db()->fetchAll(
                    'SELECT s.id, s.name, c.name AS company FROM salesmen s JOIN companies c ON c.id = s.company_id
                     WHERE s.partner_id = ? AND s.deleted_at IS NULL ORDER BY s.name',
                    [$this->partnerId()]
                )),
            ];
        });
    }

    /** One shop's memos with this partner in the last 90 days, newest first. */
    public function shopOrders(int $retailer): Response
    {
        return $this->action(fn(): array => ['orders' => array_values(array_filter(
            Order::forPartner($this->partnerId(), ['from' => date('Y-m-d', strtotime('-90 days')), 'to' => date('Y-m-d'), 'retailer_id' => $retailer]),
            static fn(array $o): bool => $o['status_key'] !== 'cancelled'
        ))]);
    }

    /** Catalog with stock: the product, stock, lot and extra-load screens share it. */
    public function products(): Response
    {
        return $this->action(function (): array {
            $pid = $this->partnerId();

            return [
                'products' => Product::forPartner($pid),
                'companies' => Product::companyOptions($pid),
                'categories' => Product::categoryOptions(),
                'unit_types' => Product::UNIT_TYPES,
            ];
        });
    }

    public function stockBook(int $id): Response
    {
        return $this->action(function () use ($id): array {
            $book = StockLedger::forProduct($this->partnerId(), $id);

            return ['rows' => array_reverse($book['rows']), 'opening' => $book['opening'], 'totals' => $book['totals']];
        });
    }

    public function lots(): Response
    {
        return $this->action(fn(): array => [
            'lots' => array_slice(Lot::forPartner($this->partnerId()), 0, 60),
            'companies' => Product::companyOptions($this->partnerId(), true),
        ]);
    }

    /**
     * Damaged goods of a day, product by product. "claim" is what the company pays back (buying price; once the
     * settlement is approved: the amount really written to the company ledger), the rest is the partner's loss.
     */
    public function damage(Request $request): Response
    {
        return $this->action(function () use ($request): array {
            $pid = $this->partnerId();
            $date = min($this->dateQuery($request, 'date'), date('Y-m-d'));
            $rows = self::db()->fetchAll(
                'SELECT d.id, d.trip_id, d.company_id, d.qty_pcs, d.amount, d.note, d.claimed_to_company, d.retailer_id,
                        d.qty_pcs * COALESCE(d.cost_pc, p.company_price) AS cost,
                        p.id AS product_id, p.name, p.image_path, c.name AS company, r.name AS shop, dm.name AS dsr
                 FROM delivery_damages d JOIN trips t ON t.id = d.trip_id JOIN delivery_men dm ON dm.id = t.dsr_id
                 JOIN products p ON p.id = d.product_id JOIN companies c ON c.id = d.company_id JOIN retailers r ON r.id = d.retailer_id
                 WHERE t.partner_id = ? AND t.trip_date = ? ORDER BY d.id',
                [$pid, $date]
            );
            $posted = [];
            $costOf = [];
            foreach ($rows as $r) {
                $key = $r['trip_id'] . '-' . $r['company_id'];
                $costOf[$key] = ($costOf[$key] ?? 0.0) + (float) $r['cost'];
                $posted[$key] ??= (float) self::db()->fetch(
                    "SELECT COALESCE(SUM(credit), 0) AS c FROM company_ledger WHERE partner_id = ? AND company_id = ? AND ref_type = 'damage_claim' AND ref_id = ?",
                    [$pid, $r['company_id'], $r['trip_id']]
                )['c'];
            }

            return ['date' => $date, 'rows' => array_map(static function (array $r) use ($posted, $costOf): array {
                $key = $r['trip_id'] . '-' . $r['company_id'];
                $cost = (float) $r['cost'];
                $settled = (int) $r['claimed_to_company'] === 1;
                $claim = $settled ? ($costOf[$key] > 0 ? $posted[$key] * $cost / $costOf[$key] : 0.0) : $cost;

                return Product::visual((int) $r['product_id'], (string) $r['name'], $r['image_path']) + [
                    'id' => (int) $r['id'], 'name' => $r['name'], 'company_id' => (int) $r['company_id'], 'company' => $r['company'],
                    'retailer_id' => (int) $r['retailer_id'], 'shop' => $r['shop'], 'dsr' => $r['dsr'], 'pcs' => (int) $r['qty_pcs'], 'note' => $r['note'],
                    'amount' => (float) $r['amount'], 'claim' => round(min($claim, (float) $r['amount']), 2), 'settled' => $settled,
                ];
            }, $rows)];
        });
    }

    /** Van expenses of a day + the vans under review, to which the partner may add one. */
    public function expenses(Request $request): Response
    {
        return $this->action(function () use ($request): array {
            $pid = $this->partnerId();
            $date = min($this->dateQuery($request, 'date'), date('Y-m-d'));

            return [
                'date' => $date,
                'expenses' => self::db()->fetchAll(
                    'SELECT e.id, e.title, e.category, e.amount, e.note, t.trip_code AS trip, dm.name AS dsr
                     FROM trip_expenses e JOIN trips t ON t.id = e.trip_id JOIN delivery_men dm ON dm.id = t.dsr_id
                     WHERE t.partner_id = ? AND t.trip_date = ? ORDER BY e.expense_at DESC, e.id DESC',
                    [$pid, $date]
                ),
                'open_trips' => self::db()->fetchAll(
                    "SELECT t.id, t.trip_code AS code, t.trip_date AS date, dm.name AS dsr FROM trips t JOIN delivery_men dm ON dm.id = t.dsr_id
                     WHERE t.partner_id = ? AND t.status = 'in_review' ORDER BY t.id",
                    [$pid]
                ),
                'types' => self::expenseTypes(),
            ];
        });
    }

    public function bank(): Response
    {
        return $this->action(fn(): array => ['companies' => array_map(
            fn(array $c): array => $c + ['book' => CompanyLedger::book($this->partnerId(), $c['id'])],
            CompanyLedger::summary($this->partnerId())
        )]);
    }

    public function statement(Request $request): Response
    {
        return $this->action(function () use ($request): array {
            $to = $this->dateQuery($request, 'to');
            $from = $this->dateQuery($request, 'from', date('Y-m-01', strtotime($to)));

            return ['from' => $from, 'to' => $to, 'statement' => CompanyLedger::statement($this->partnerId(), $this->intInput($request, 'company') ?? 0, $from, $to)];
        });
    }

    public function readySell(): Response
    {
        return $this->action(fn(): array => [
            'products' => ReadySale::products($this->partnerId()),
            'shops' => ReadySale::shops($this->partnerId(), ''),
            'markets' => ReadySale::markets($this->partnerId()),
        ]);
    }

    /** Due book per shop, riskiest first. `payable` = what can be taken now (approved memos of settled vans). */
    public function dues(): Response
    {
        return $this->action(function (): array {
            $pid = $this->partnerId();
            $dues = Due::all($pid);
            $books = Due::shopBooks($pid, $dues);
            $shops = [];
            foreach ($dues as $d) {
                $rid = $d['retailer_id'];
                $shops[$rid] ??= ['id' => $rid, 'name' => $d['retailer'], 'phone' => $d['phone'], 'limit' => $d['limit'], 'due' => 0.0, 'payable' => 0.0,
                    'age' => 0, 'open' => [], 'waiting' => [], 'book' => array_reverse($books[$rid] ?? [])];
                if ($d['state'] === 'done') {
                    continue;
                }
                $shops[$rid]['due'] = round($shops[$rid]['due'] + $d['remaining'], 2);
                $shops[$rid]['age'] = max($shops[$rid]['age'], $d['age']);
                if ($d['state'] === 'pending') {
                    $shops[$rid]['waiting'][] = ['id' => $d['id'], 'code' => $d['code'], 'remaining' => $d['remaining']];
                } elseif ($d['settled']) {
                    $shops[$rid]['payable'] = round($shops[$rid]['payable'] + $d['remaining'], 2);
                    $shops[$rid]['open'][] = ['code' => $d['code'], 'age' => $d['age'], 'remaining' => $d['remaining']];
                }
            }
            $shops = array_values($shops);
            usort($shops, static fn(array $a, array $b): int => [$b['due'] > 0, $b['age'], $b['due']] <=> [$a['due'] > 0, $a['age'], $a['due']]);

            return [
                'shops' => $shops,
                'settings' => Due::settings($pid),
                'today' => Due::collectedToday($pid),
                'requests' => array_values(array_filter(DueRequest::forPartner($pid), static fn(array $q): bool => $q['status'] === 'pending')),
            ];
        });
    }

    public function deliveryMen(Request $request): Response
    {
        return $this->action(function () use ($request): array {
            $month = DsrMonitor::validMonth((string) $request->query('month', date('Y-m')));

            return ['month' => $month, 'rows' => DsrMonitor::overview($this->partnerId(), $month)];
        });
    }

    public function dmLedger(Request $request, int $id): Response
    {
        return $this->action(function () use ($request, $id): array {
            $month = DsrMonitor::validMonth((string) $request->query('month', date('Y-m')));
            foreach (DsrMonitor::overview($this->partnerId(), $month) as $row) {
                if ($row['id'] === $id) {
                    return ['row' => $row, 'ledger' => DsrMonitor::ledger($this->partnerId(), $row, $month)];
                }
            }
            throw new HttpError('ডেলিভারি ম্যান পাওয়া যায়নি।', 404);
        });
    }

    public function settings(): Response
    {
        return $this->action(function (): array {
            $pid = $this->partnerId();
            $p = self::db()->fetch('SELECT name, owner_name, phone, trade_license, address, logo_path FROM partners WHERE id = ?', [$pid]);
            $p['logo'] = $p['logo_path'] ? url((string) $p['logo_path']) : null;
            unset($p['logo_path']);

            return [
                'partner' => $p,
                'companies' => array_map(static fn(array $c): array => ['id' => (int) $c['id'], 'name' => $c['name'], 'on' => (int) $c['is_active'] === 1], self::db()->fetchAll(
                    "SELECT c.id, c.name, pc.is_active FROM partner_companies pc JOIN companies c ON c.id = pc.company_id
                     WHERE pc.partner_id = ? AND c.deleted_at IS NULL AND c.status = 'active' ORDER BY c.name",
                    [$pid]
                )),
                'srs' => array_column(self::db()->fetchAll(
                    "SELECT name FROM salesmen WHERE partner_id = ? AND deleted_at IS NULL AND status = 'active' ORDER BY name",
                    [$pid]
                ), 'name'),
                'dm_count' => (int) self::db()->fetch(
                    "SELECT COUNT(*) AS n FROM delivery_men WHERE partner_id = ? AND deleted_at IS NULL AND status = 'active'",
                    [$pid]
                )['n'],
                'due' => Due::settings($pid),
            ];
        });
    }
}
