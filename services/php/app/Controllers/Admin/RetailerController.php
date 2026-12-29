<?php

declare(strict_types=1);

namespace App\Controllers\Admin;

use App\Models\ActivityLog;
use App\Models\Retailer;
use App\Models\RetailerProfile;
use App\Support\HttpError;
use Core\Database;
use Core\Request;
use Core\Response;

/** Retailer profiling, edit and soft delete (status = inactive; nothing is ever removed). */
final class RetailerController extends AdminController
{
    private const PER_PAGE = 50;

    public function index(Request $request): Response
    {
        $all = RetailerProfile::all();
        $shops = array_filter($all, static fn(array $s): bool => $s['status'] === 'active');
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

        $pool = $filter === 'deleted' ? array_diff_key($all, $shops) : $shops;
        $rows = array_values(array_filter($pool, static function (array $s) use ($q, $filter): bool {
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

    public function duplicates(): Response
    {
        return $this->view('admin.retailer-duplicates', [
            'title' => 'Retailers',
            'activeNav' => 'retailers',
            'groups' => RetailerProfile::duplicates(),
        ]);
    }

    public function update(Request $request, int $id): Response
    {
        return $this->action(function () use ($request, $id): array {
            $data = $this->check($request, [
                'name' => ['required', 'string', 'max:150'],
                'owner_name' => ['nullable', 'string', 'max:150'],
                'number' => ['nullable', 'string', 'max:30'],
                'address' => ['required', 'string', 'max:255'],
                'lat' => ['required', 'numeric'],
                'lng' => ['required', 'numeric'],
            ]);
            $old = (string) (Retailer::findForPartner(0, $id)['phone'] ?? '');
            $phone = (string) $data['number'];
            if ($phone !== '' && $phone !== $old) { // an unchanged old-format number is left as it is
                $phone = $this->phone($data);
            }

            $shop = Retailer::updateBySr($id, [
                'name' => (string) $data['name'],
                'owner_name' => (string) $data['owner_name'] === '' ? null : (string) $data['owner_name'],
                'phone' => $phone === '' ? null : $phone,
                'address' => (string) $data['address'],
                'lat' => round((float) $data['lat'], 7),
                'lng' => round((float) $data['lng'], 7),
                'photo_path' => null, // keeps the current photo
            ]);
            ActivityLog::record('Updated', 'Retailer', "Edited retailer \"{$shop['name']}\" (#{$id})");

            return ['message' => 'Saved.'];
        });
    }

    public function destroy(int $id): Response
    {
        return $this->action(function () use ($id): array {
            $shop = RetailerProfile::all()[$id] ?? throw new HttpError('Retailer not found.', 404);
            // A deleted shop leaves every SR / DSR list, so money or goods still open would get stuck
            if ($shop['due'] > 0) {
                throw new HttpError('এই দোকানের বাকি আছে (৳' . number_format($shop['due']) . ')। আদায় না হওয়া পর্যন্ত ডিলিট করা যাবে না।', 422);
            }
            if (Database::getInstance()->fetch("SELECT id FROM orders WHERE retailer_id = ? AND status IN ('pending', 'assigned') LIMIT 1", [$id]) !== null) {
                throw new HttpError('এই দোকানের অর্ডার এখনো ডেলিভারি হয়নি। আগে সেটা শেষ করুন বা বাতিল করুন।', 422);
            }
            $this->setStatus($shop, 'inactive', 'Deleted');

            return ['message' => 'Deleted.'];
        });
    }

    public function restore(int $id): Response
    {
        return $this->action(function () use ($id): array {
            $shop = Database::getInstance()->fetch('SELECT id, name FROM retailers WHERE id = ?', [$id])
                ?? throw new HttpError('Retailer not found.', 404);
            $this->setStatus($shop, 'active', 'Updated');

            return ['message' => 'Restored.'];
        });
    }

    /** @param array<string, mixed> $shop */
    private function setStatus(array $shop, string $status, string $action): void
    {
        Database::getInstance()->execute('UPDATE retailers SET status = ? WHERE id = ?', [$status, $shop['id']]);
        ActivityLog::record($action, 'Retailer', ($status === 'active' ? 'Restored' : 'Deleted') . " retailer \"{$shop['name']}\" (#{$shop['id']})");
    }

    public function show(int $id): Response
    {
        $data = RetailerProfile::detail($id);

        return $this->view('admin.retailer-profile', $data + ['title' => 'Retailers', 'activeNav' => 'retailers']);
    }
}
