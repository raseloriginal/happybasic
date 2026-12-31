<?php

declare(strict_types=1);

namespace App\Controllers\Api;

use App\Controllers\Concerns\JsonActions;
use App\Models\ActivityLog;
use App\Models\Retailer;
use App\Support\ApiUrl;
use App\Support\HttpError;
use App\Support\ImageUpload;
use App\Support\Phone;
use Core\Controller;
use Core\Database;
use Core\Request;
use Core\Response;

/** Retailers for Egglaand: list, read, add, edit. Dues are never exposed. See docs/api/external.md. */
final class ExternalRetailerController extends Controller
{
    use JsonActions;

    /** GET: every shop (inactive too, so deletions sync). ?updated_since= &after_id= &limit= */
    public function index(Request $request): Response
    {
        return $this->action(function () use ($request): array {
            $db = Database::getInstance();
            $now = $db->fetch('SELECT NOW() AS t')['t'];
            $limit = min(1000, max(1, (int) $request->input('limit', 500)));
            $where = 'id > ?';
            $args = [(int) $request->input('after_id', 0)];

            $since = trim((string) $request->input('updated_since', ''));
            if ($since !== '') {
                if (preg_match('/^\d{4}-\d{2}-\d{2}( \d{2}:\d{2}:\d{2})?$/', $since) !== 1) {
                    throw new HttpError('updated_since must be YYYY-MM-DD HH:MM:SS.', 422);
                }
                $where .= ' AND updated_at >= ?';
                $args[] = $since;
            }

            $rows = $db->fetchAll("SELECT * FROM retailers WHERE {$where} ORDER BY id LIMIT {$limit}", $args);

            return [
                'retailers' => array_map([self::class, 'shape'], $rows),
                'next_after_id' => count($rows) === $limit ? (int) $rows[$limit - 1]['id'] : null,
                'server_time' => $now,
            ];
        });
    }

    public function show(int $id): Response
    {
        return $this->action(fn(): array => ['retailer' => self::shape($this->row($id))]);
    }

    public function store(Request $request): Response
    {
        return $this->action(function () use ($request): array {
            $d = $this->fields($request, null);
            $id = (int) Retailer::create(0, null, $d)['id'];
            if ($d['photo_path'] !== null) {
                Retailer::updateBySr($id, $d);
            }
            ActivityLog::record('Created', 'Retailer', "Egglaand added retailer \"{$d['name']}\" (#{$id})");

            return ['retailer' => self::shape($this->row($id))];
        });
    }

    /** Only the fields sent are changed. */
    public function update(Request $request, int $id): Response
    {
        return $this->action(function () use ($request, $id): array {
            $d = $this->fields($request, $this->row($id));
            Retailer::updateBySr($id, $d);
            ActivityLog::record('Updated', 'Retailer', "Egglaand edited retailer \"{$d['name']}\" (#{$id})");

            return ['retailer' => self::shape($this->row($id))];
        });
    }

    /**
     * Validated shop data; fields not sent come from $old (null = new shop).
     *
     * @param array<string, mixed>|null $old
     * @return array<string, mixed>
     */
    private function fields(Request $request, ?array $old): array
    {
        $need = $old === null ? 'required' : 'nullable';
        $in = $this->check($request, [
            'name' => "{$need}|string|max:150",
            'owner_name' => 'nullable|string|max:150',
            'phone' => 'nullable|string|max:30',
            'address' => 'nullable|string|max:255',
            'lat' => "{$need}|numeric",
            'lng' => "{$need}|numeric",
        ]);
        $pick = static fn(string $k): mixed => $request->has($k) ? ($in[$k] ?? '') : ($old[$k] ?? '');

        $name = trim((string) $pick('name'));
        if ($name === '') {
            throw new HttpError('name is required.', 422);
        }

        // An empty phone never clears the stored one: the shop signs in with it.
        $phone = $old['phone'] ?? null;
        if (trim((string) ($in['phone'] ?? '')) !== '') {
            $phone = Phone::normalize((string) $in['phone'])
                ?? throw new HttpError('phone must be a valid Bangladeshi mobile number.', 422);
        }

        $file = $request->file('photo');
        $owner = trim((string) $pick('owner_name'));

        return [
            'name' => $name,
            'owner_name' => $owner === '' ? null : $owner,
            'phone' => $phone,
            'address' => (string) $pick('address'),
            'lat' => round((float) $pick('lat'), 7),
            'lng' => round((float) $pick('lng'), 7),
            'photo_path' => $file !== null && ($file['error'] ?? UPLOAD_ERR_NO_FILE) !== UPLOAD_ERR_NO_FILE
                ? ImageUpload::store($request, 'photo', 'retailers', 480)
                : null,
        ];
    }

    /** @return array<string, mixed> */
    private function row(int $id): array
    {
        return Database::getInstance()->fetch('SELECT * FROM retailers WHERE id = ?', [$id])
            ?? throw new HttpError('Retailer not found.', 404);
    }

    /** @param array<string, mixed> $r */
    private static function shape(array $r): array
    {
        return [
            'id' => (int) $r['id'],
            'name' => $r['name'],
            'owner_name' => (string) ($r['owner_name'] ?? ''),
            'phone' => (string) ($r['phone'] ?? ''),
            'address' => $r['address'],
            'lat' => (float) $r['lat'],
            'lng' => (float) $r['lng'],
            'photo' => ApiUrl::abs($r['photo_path'] ?? null),
            'status' => $r['status'],
            'updated_at' => $r['updated_at'],
        ];
    }
}
