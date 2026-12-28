<?php

declare(strict_types=1);

namespace App\Controllers\Partner;

use App\Models\Analytics;
use App\Models\AnalyticsTabs;
use App\Models\Damage;
use App\Models\Product;
use Core\Request;
use Core\Response;

final class AnalyticsController extends PartnerController
{
    public function index(Request $request): Response
    {
        $pid = $this->partnerId();
        $today = new \DateTimeImmutable('today');
        $ranges = [
            'today' => [$today, $today],
            '7d' => [$today->modify('-6 days'), $today],
            'month' => [$today->modify('first day of this month'), $today],
            'last' => [$today->modify('first day of last month'), $today->modify('last day of last month')],
        ];
        $range = (string) $request->input('range', 'month');
        if ($range === 'custom') {
            $from = $this->dateQuery($request, 'from');
            $to = $this->dateQuery($request, 'to');
            if ($from > $to) {
                [$from, $to] = [$to, $from];
            }
        } else {
            $range = isset($ranges[$range]) ? $range : 'month';
            [$from, $to] = array_map(static fn(\DateTimeImmutable $d): string => $d->format('Y-m-d'), $ranges[$range]);
        }

        // Compare with the same number of days just before the range
        $start = new \DateTimeImmutable($from);
        $days = $start->diff(new \DateTimeImmutable($to))->days + 1;
        $prevFrom = $start->modify("-{$days} days")->format('Y-m-d');
        $prevTo = $start->modify('-1 day')->format('Y-m-d');

        $filters = [];
        foreach (['company', 'category', 'product', 'sr', 'dsr'] as $key) {
            $filters[$key] = $this->intInput($request, $key);
        }
        $filtered = array_filter($filters) !== [];
        // Count a sale on the day it was ordered, or the day the van delivered it (day closing, old CRM)
        $filters['basis'] = $request->input('basis') === 'delivery' ? 'delivery' : 'order';

        if ($request->input('export') === 'csv') {
            return $this->csv(Analytics::breakdown($pid, $from, $to, $filters, 'product'), "analytics-{$from}-{$to}.csv");
        }

        $tab = (string) $request->input('tab');
        $tab = in_array($tab, ['sales', 'stock', 'team', 'shops', 'money'], true) ? $tab : 'overview';
        $data = [
            'title' => 'বিশ্লেষণ',
            'activeNav' => 'analytics',
            'tab' => $tab,
            'range' => $range,
            'from' => $from,
            'to' => $to,
            'prevFrom' => $prevFrom,
            'prevTo' => $prevTo,
            'filters' => $filters,
            'filtered' => $filtered,
            'companies' => Product::companyOptions($pid),
            'categories' => Product::categoryOptions(),
            'options' => Analytics::filterOptions($pid),
            'now' => Analytics::totals($pid, $from, $to, $filters),
            'prev' => Analytics::totals($pid, $prevFrom, $prevTo, $filters),
            'series' => Analytics::series($pid, $from, $to, $filters),
        ];

        if ($tab === 'overview') {
            $data['due'] = $filters['product'] === null && $filters['category'] === null
                ? Analytics::newDue($pid, $from, $to, $filters) : null;
            $data['stock'] = Analytics::stock($pid, $filters);
            $data['damagePending'] = Damage::pendingCount($pid);
        } elseif ($tab === 'sales') {
            foreach (['company', 'product', 'sr', 'weekday'] as $by) {
                $data['by'][$by] = Analytics::breakdown($pid, $from, $to, $filters, $by);
            }
            $data['deductions'] = $filtered ? null : Analytics::deductions($pid, $from, $to, $filters);
        } elseif ($tab === 'stock') {
            $data['products'] = AnalyticsTabs::products($pid, $from, $to, $filters);
        } elseif ($tab === 'team') {
            $data['srs'] = AnalyticsTabs::srs($pid, $from, $to, $filters);
            $data['dsrs'] = AnalyticsTabs::dsrs($pid, $from, $to, $filters);
        } elseif ($tab === 'shops') {
            $data['shops'] = AnalyticsTabs::shops($pid, $from, $to, $filters);
            $areas = [];
            foreach (AnalyticsTabs::srs($pid, $from, $to, $filters) as $sr) {
                $areas[$sr['area']] = ($areas[$sr['area']] ?? 0) + (float) $sr['delivered'];
            }
            arsort($areas);
            $data['areas'] = array_map(static fn($area, float $v): array => ['area' => (string) $area, 'delivered' => $v], array_keys($areas), array_values($areas));
        } else {
            $data['money'] = AnalyticsTabs::money($pid, $from, $to);
        }

        return $this->view('partner.analytics', $data);
    }

    /** @param list<array<string, mixed>> $rows */
    private function csv(array $rows, string $filename): Response
    {
        $out = fopen('php://temp', 'r+');
        fputcsv($out, ['Product', 'Pieces', 'Sales', 'Gross profit', 'Margin %']);
        foreach ($rows as $r) {
            // A leading =, +, - or @ would run as a formula in Excel
            $name = preg_match('/^[=+\-@]/', $r['name']) ? "'" . $r['name'] : $r['name'];
            fputcsv($out, [$name, $r['pcs'], round($r['sales'], 2), round($r['profit'], 2), $r['margin']]);
        }
        rewind($out);

        return Response::make("\xEF\xBB\xBF" . stream_get_contents($out), 200, [
            'Content-Type' => 'text/csv; charset=UTF-8',
            'Content-Disposition' => 'attachment; filename="' . $filename . '"',
        ]);
    }
}
