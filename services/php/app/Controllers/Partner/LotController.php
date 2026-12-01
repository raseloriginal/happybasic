<?php

declare(strict_types=1);

namespace App\Controllers\Partner;

use App\Models\Lot;
use App\Models\Product;
use App\Support\HttpError;
use Core\Request;
use Core\Response;

final class LotController extends PartnerController
{
    private const MAX_PHOTO_BYTES = 5 * 1024 * 1024;
    private const PHOTO_TYPES = ['image/jpeg' => 'jpg', 'image/png' => 'png', 'image/webp' => 'webp'];

    public function index(): Response
    {
        $pid = $this->partnerId();

        return $this->view('partner.lots', [
            'title' => 'লট · মাল আসা',
            'activeNav' => 'lots',
            'companies' => Product::companyOptions($pid),
            'onCompanies' => Product::companyOptions($pid, true),
            'products' => Product::forPartner($pid, null, true),
            'lots' => Lot::forPartner($pid),
        ]);
    }

    public function store(Request $request): Response
    {
        return $this->action(function () use ($request): array {
            $data = $this->check($request, [
                'company_id' => 'required|integer',
                'source' => 'nullable|in:company,dealer,hub',
                'challan_no' => 'nullable|string|max:60',
                'vehicle' => 'nullable|string|max:100',
                'received_by' => 'nullable|string|max:100',
                'notes' => 'nullable|string|max:255',
            ], ['company_id.required' => 'অনুগ্রহ করে একটি কোম্পানি নির্বাচন করুন।']);
            $date = $this->dateInput($request, 'lot_date');
            if ($date > date('Y-m-d')) {
                throw new HttpError('লটের তারিখ ভবিষ্যতের হতে পারবে না।', 422, ['lot_date' => ['ভবিষ্যতের তারিখ।']]);
            }

            $items = $this->items($request);
            if ($items === []) {
                throw new HttpError('অন্তত একটি পণ্য যোগ করুন।', 422);
            }

            $clean = static fn(?string $v): ?string => $v !== null && trim($v) !== '' ? trim($v) : null;
            $lot = Lot::create($this->partnerId(), [
                'company_id' => (int) $data['company_id'],
                'received_date' => $date,
                'source' => $data['source'] ?: 'company',
                'challan_no' => $clean($data['challan_no'] ?? null),
                'vehicle' => $clean($data['vehicle'] ?? null),
                'received_by' => $clean($data['received_by'] ?? null),
                'challan_photo' => $this->storePhoto($request),
                'notes' => $data['notes'] ?: null,
                'items' => $items,
            ]);
            $this->log('Created', 'Lot', "Partner received lot {$lot['code']} ({$lot['company']})");

            return ['message' => 'লট ' . \App\Support\Bn::digits($lot['code']) . ' (' . \App\Support\Bn::num($lot['items_count']) . 'টি পণ্য) স্টকে যোগ হয়েছে।', 'lot' => $lot];
        });
    }

    /** POST (not PUT) so a new challan photo can ride along. Items are sent only while the lot is still untouched. */
    public function update(Request $request, int $id): Response
    {
        return $this->action(function () use ($request, $id): array {
            $data = $this->check($request, [
                'challan_no' => 'nullable|string|max:60',
                'vehicle' => 'nullable|string|max:100',
                'received_by' => 'nullable|string|max:100',
            ]);
            $date = $this->dateInput($request, 'lot_date');
            if ($date > date('Y-m-d')) {
                throw new HttpError('লটের তারিখ ভবিষ্যতের হতে পারবে না।', 422, ['lot_date' => ['ভবিষ্যতের তারিখ।']]);
            }
            $clean = static fn(?string $v): ?string => $v !== null && trim($v) !== '' ? trim($v) : null;
            $lot = Lot::update($this->partnerId(), $id, [
                'received_date' => $date,
                'challan_no' => $clean($data['challan_no'] ?? null),
                'vehicle' => $clean($data['vehicle'] ?? null),
                'received_by' => $clean($data['received_by'] ?? null),
                'challan_photo' => $this->storePhoto($request),
                'items' => $request->input('items') !== null ? $this->items($request) : null,
            ]);
            $this->log('Updated', 'Lot', "Partner edited lot {$lot['code']} ({$lot['company']})");

            return ['message' => 'লট ' . \App\Support\Bn::digits($lot['code']) . ' আপডেট হয়েছে।', 'lot' => $lot];
        });
    }

    /** @return list<array{product_id:int, pcs:int, invoice_pcs:?int, batch_no:?string, price_pc:float, expire_date:string}> */
    private function items(Request $request): array
    {
        $items = [];
        foreach ((array) $request->input('items', []) as $row) {
            if (!is_array($row)) {
                continue;
            }
            $expire = (string) ($row['expire_date'] ?? '');
            $d = \DateTime::createFromFormat('!Y-m-d', $expire);
            if ($d === false || $d->format('Y-m-d') !== $expire) {
                throw new HttpError('প্রতিটি পণ্যে সঠিক মেয়াদ শেষের তারিখ দিন।', 422);
            }
            $invoice = $row['invoice_pcs'] ?? null;
            $batch = trim((string) ($row['batch_no'] ?? ''));
            $items[] = [
                'product_id' => (int) ($row['product_id'] ?? 0),
                'pcs' => (int) ($row['pcs'] ?? 0),
                'invoice_pcs' => is_numeric($invoice) && (int) $invoice >= 0 ? (int) $invoice : null,
                'batch_no' => $batch !== '' ? mb_substr($batch, 0, 60) : null,
                'price_pc' => round((float) ($row['price_pc'] ?? 0), 4),
                'expire_date' => $expire,
            ];
        }

        return $items;
    }

    public function destroy(int $id): Response
    {
        return $this->action(function () use ($id): array {
            $lot = Lot::delete($this->partnerId(), $id);
            $this->log('Deleted', 'Lot', "Partner deleted lot {$lot['code']}");
            return ['message' => 'লট ' . \App\Support\Bn::digits($lot['code']) . ' মুছে ফেলা হয়েছে এবং এর স্টক বাদ দেওয়া হয়েছে।'];
        });
    }

    /** Optional photo of the challan (JPG / PNG / WebP, ≤ 5 MB). */
    private function storePhoto(Request $request): ?string
    {
        $file = $request->file('challan_photo');
        if ($file === null || ($file['error'] ?? UPLOAD_ERR_NO_FILE) === UPLOAD_ERR_NO_FILE) {
            return null;
        }
        if ($file['error'] !== UPLOAD_ERR_OK || !is_uploaded_file($file['tmp_name'])) {
            throw new HttpError('ছবি আপলোড হয়নি। আবার চেষ্টা করুন।', 422);
        }
        if ($file['size'] > self::MAX_PHOTO_BYTES) {
            throw new HttpError('ছবি ৫ MB-এর বেশি হতে পারবে না।', 422);
        }
        $info = @getimagesize($file['tmp_name']);
        $ext = self::PHOTO_TYPES[$info['mime'] ?? ''] ?? null;
        if ($ext === null) {
            throw new HttpError('ছবি JPG, PNG বা WebP হতে হবে।', 422);
        }
        $dir = base_path('public/uploads/challans');
        if (!is_dir($dir) && !mkdir($dir, 0775, true) && !is_dir($dir)) {
            throw new HttpError('ছবি সেভ করা যায়নি।', 500);
        }
        $name = bin2hex(random_bytes(12)) . '.' . $ext;
        if (!move_uploaded_file($file['tmp_name'], $dir . '/' . $name)) {
            throw new HttpError('ছবি সেভ করা যায়নি।', 500);
        }

        return 'uploads/challans/' . $name;
    }
}
