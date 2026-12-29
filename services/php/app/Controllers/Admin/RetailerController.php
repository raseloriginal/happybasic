<?php

declare(strict_types=1);

namespace App\Controllers\Admin;

use App\Models\RetailerProfile;
use Core\Request;
use Core\Response;

/** Read-only retailer profiling. */
final class RetailerController extends AdminController
{
    private const PER_PAGE = 50;

    public function index(Request $request): Response
    {
        $shops = RetailerProfile::all();
        $summary = ['shops' => count($shops), 'active' => 0, 'risk' => 0, 'lost' => 0, 'new' => 0, 'due' => 0.0, 'owing' => 0];
        foreach ($shops as $s) {
            $summary[$s['segment']]++;
            $summary['due'] += $s['due'];
            $summary['owing'] += $s['due'] > 0 ? 1 : 0;
        }

        $q = trim((string) $request->query('q', ''));
        $filter = (string) $request->query('filter', '');
        $sort = (string) $request->query('sort', 'total');
        $sort = in_array($sort, ['total', 'score', 'due', 'last', 'name'], true) ? $sort : 'total';

        $rows = array_values(array_filter($shops, static function (array $s) use ($q, $filter): bool {
            if ($q !== '' && mb_stripos("{$s['name']} {$s['owner_name']} {$s['phone']} {$s['address']} #{$s['id']}", $q) === false) {
                return false;
            }

            return match ($filter) {
                'active', 'risk', 'lost', 'new' => $s['segment'] === $filter,
                'due' => $s['due'] > 0,
                'A', 'B', 'C', 'D' => $s['grade'] === $filter,
                default => true,
            };
        }));
        if ($sort !== 'name') {
            usort($rows, static fn(array $a, array $b): int => $b[$sort] <=> $a[$sort]);
        }

        $pages = max(1, (int) ceil(count($rows) / self::PER_PAGE));
        $page = min($pages, max(1, (int) $request->query('page', 1)));

        return $this->view('admin.retailers', [
            'title' => 'Retailers',
            'activeNav' => 'retailers',
            'summary' => $summary,
            'rows' => array_slice($rows, ($page - 1) * self::PER_PAGE, self::PER_PAGE),
            'found' => count($rows),
            'page' => $page,
            'pages' => $pages,
            'q' => $q,
            'filter' => $filter,
            'sort' => $sort,
        ]);
    }

    public function show(int $id): Response
    {
        $data = RetailerProfile::detail($id);

        return $this->view('admin.retailer-profile', $data + ['title' => 'Retailers', 'activeNav' => 'retailers']);
    }
}
