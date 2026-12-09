<?php

declare(strict_types=1);

namespace App\Controllers\Partner;

use App\Models\Product;
use App\Support\HttpError;
use Core\Request;
use Core\Database;
use Core\Response;
use Core\Validator;

final class ProductController extends PartnerController
{
    private const MAX_IMAGE_BYTES = 3 * 1024 * 1024;
    private const IMAGE_TYPES = ['image/jpeg' => 'jpg', 'image/png' => 'png', 'image/webp' => 'webp'];

    public function index(): Response
    {
        $pid = $this->partnerId();

        return $this->view('partner.products', [
            'title' => 'পণ্য',
            'activeNav' => 'products',
            'products' => Product::forPartner($pid),
            'companies' => Product::companyOptions($pid),
            'categories' => Product::categoryOptions(),
            'unitTypes' => Product::UNIT_TYPES,
        ]);
    }

    public function store(Request $request): Response
    {
        return $this->action(function () use ($request): array {
            $data = $this->payload($request);
            $data['status'] = 'active';
            $data['image_path'] = $this->storeImage($request);
            $p = Product::present(Product::create($this->partnerId(), $data));
            $this->log('Created', 'Product', "Partner added product \"{$p['name']}\"");
            return ['message' => "\"{$p['name']}\" পণ্যটি যোগ হয়েছে। স্টকে আনতে লট গ্রহণ করুন।", 'product' => $p];
        });
    }

    /** Bulk add: JSON {rows:[{name, company_id, category_id, unit_type, quantity_per_unit, price_mode, margin|sell_price_unit, mrp}]}; all or nothing. */
    public function bulk(Request $request): Response
    {
        return $this->action(function () use ($request): array {
            $rows = $request->json('rows');
            if (!is_array($rows) || $rows === []) {
                throw new HttpError('অন্তত একটি পণ্য লিখুন।', 422);
            }
            if (count($rows) > 500) {
                throw new HttpError('একবারে সর্বোচ্চ ৫০০টি পণ্য যোগ করা যাবে।', 422);
            }
            $pid = $this->partnerId();
            $made = Database::getInstance()->transaction(function () use ($rows, $pid): array {
                $out = [];
                $seen = [];
                foreach (array_values($rows) as $i => $row) {
                    $n = $i + 1;
                    try {
                        $data = $this->clean(is_array($row) ? $row : []);
                        $key = $data['company_id'] . '|' . mb_strtolower($data['name']);
                        if (isset($seen[$key])) {
                            throw new HttpError("একই নাম দুইবার আছে (সারি {$seen[$key]})।", 422);
                        }
                        $seen[$key] = $n;
                        $data['status'] = 'active';
                        $data['image_path'] = null;
                        $out[] = Product::present(Product::create($pid, $data));
                    } catch (HttpError $e) {
                        throw new HttpError("সারি {$n}: " . $e->getMessage(), 422, ['row' => [(string) $n]]);
                    }
                }
                return $out;
            });
            $this->log('Created', 'Product', 'Partner bulk-added ' . count($made) . ' products');
            return ['message' => count($made) . 'টি পণ্য যোগ হয়েছে। স্টকে আনতে লট গ্রহণ করুন।', 'products' => $made];
        });
    }

    /** Image for one product: a file ("image") or a web link ("url"). Bulk add calls this per row. */
    public function image(Request $request, int $id): Response
    {
        return $this->action(function () use ($request, $id): array {
            $pid = $this->partnerId();
            Product::findOrFail($pid, $id);
            $url = trim((string) $request->input('url', ''));
            $path = $url !== '' ? $this->downloadImage($url) : $this->storeImage($request);
            if ($path === null) {
                throw new HttpError('ছবি দিন।', 422);
            }
            return ['message' => 'ছবি সেভ হয়েছে।', 'product' => Product::present(Product::setImage($pid, $id, $path))];
        });
    }

    /** POST (not PUT) so the multipart form can carry a new image. */
    public function update(Request $request, int $id): Response
    {
        return $this->action(function () use ($request, $id): array {
            $data = $this->payload($request);
            $data['status'] = $this->statusFrom($request);
            $data['image_path'] = $this->storeImage($request);
            $p = Product::present(Product::update($this->partnerId(), $id, $data));
            $this->log('Updated', 'Product', "Partner updated product \"{$p['name']}\"");
            return ['message' => "\"{$p['name']}\" পণ্যটি হালনাগাদ হয়েছে।", 'product' => $p];
        });
    }

    public function history(int $id): Response
    {
        return $this->action(fn(): array => ['history' => Product::history($this->partnerId(), $id)]);
    }

    /** চালু / বন্ধ: a switched-off product is hidden from the SR order list. */
    public function toggle(int $id): Response
    {
        return $this->action(function () use ($id): array {
            $row = Product::findOrFail($this->partnerId(), $id);
            $p = Product::present(Product::setStatus($this->partnerId(), $id, $row['status'] === 'active' ? 'inactive' : 'active'));
            $this->log('Updated', 'Product', "Partner switched product \"{$p['name']}\" " . ($row['status'] === 'active' ? 'off' : 'on'));
            return ['message' => "\"{$p['name']}\" " . ($row['status'] === 'active' ? 'বন্ধ করা হয়েছে।' : 'চালু করা হয়েছে।'), 'product' => $p];
        });
    }

    public function destroy(int $id): Response
    {
        return $this->action(function () use ($id): array {
            $row = Product::delete($this->partnerId(), $id);
            $this->log('Deleted', 'Product', "Partner deleted product \"{$row['name']}\"");
            return ['message' => "\"{$row['name']}\" পণ্যটি মুছে ফেলা হয়েছে।"];
        });
    }

    /** @return array<string, mixed> */
    private function payload(Request $request): array
    {
        return $this->clean($request->all());
    }

    /**
     * @param array<string, mixed> $input
     * @return array<string, mixed>
     */
    private function clean(array $input): array
    {
        $input = array_map(static fn($v) => is_string($v) ? trim($v) : $v, $input);
        $rules = [
            'name' => 'required|string|max:150',
            'company_id' => 'required|integer',
            'category_id' => 'required|integer',
            'unit_type' => 'required|string|max:30',
            'quantity_per_unit' => 'required|integer',
            'price_mode' => 'nullable|in:margin,price',
            'margin' => 'nullable|numeric',
            'sell_price_unit' => 'nullable|numeric',
            'mrp' => 'nullable|numeric',
        ];
        $v = Validator::make($input, $rules, ['company_id.required' => 'অনুগ্রহ করে কোম্পানি নির্বাচন করুন।', 'category_id.required' => 'অনুগ্রহ করে ক্যাটাগরি নির্বাচন করুন।']);
        if ($v->fails()) {
            throw new HttpError($v->first() ?? 'Invalid input.', 422, $v->errors());
        }
        $data = $v->validated();
        foreach (array_keys($rules) as $key) {
            $data[$key] ??= null;
        }

        $qpu = (int) $data['quantity_per_unit'];
        if ($qpu < 1 || $qpu > 100000) {
            throw new HttpError('প্রতি ইউনিটে পিস সংখ্যা কমপক্ষে 1 হতে হবে।', 422, ['quantity_per_unit' => ['কমপক্ষে 1 হতে হবে।']]);
        }
        $mode = $data['price_mode'] === 'price' ? 'price' : 'margin';
        $sell = $mode === 'price' ? round((float) $data['sell_price_unit'], 2) : null;
        if ($sell !== null && ($sell <= 0 || $sell > 9999999)) {
            throw new HttpError('বিক্রি দর সঠিক দিন (প্রতি ইউনিট)।', 422, ['sell_price_unit' => ['সঠিক দর দিন।']]);
        }
        $margin = $mode === 'price' ? 0.0 : round((float) $data['margin'], 2);
        if (($mode === 'margin' && (string) $data['margin'] === '') || $margin < 0 || $margin > 999) {
            throw new HttpError('মার্জিন 0 থেকে 999% এর মধ্যে দিন।', 422, ['margin' => ['সঠিক মার্জিন দিন।']]);
        }

        $mrp = ($data['mrp'] ?? '') === '' || $data['mrp'] === null ? null : round((float) $data['mrp'], 2);
        if ($mrp !== null && ($mrp <= 0 || $mrp > 9999999)) {
            throw new HttpError('MRP সঠিক দিন (প্রতি পিস)।', 422, ['mrp' => ['সঠিক MRP দিন।']]);
        }

        return [
            'name' => (string) $data['name'],
            'company_id' => (int) $data['company_id'],
            'category_id' => (int) $data['category_id'],
            'unit_type' => (string) $data['unit_type'],
            'qty_per_unit' => $qpu,
            'dealer_margin' => $margin,
            'price_mode' => $mode,
            'sell_price_unit' => $sell,
            'mrp' => $mrp,
        ];
    }

    private function storeImage(Request $request): ?string
    {
        $file = $request->file('image');
        if ($file === null || ($file['error'] ?? UPLOAD_ERR_NO_FILE) === UPLOAD_ERR_NO_FILE) {
            return null;
        }
        if ($file['error'] !== UPLOAD_ERR_OK || !is_uploaded_file($file['tmp_name'])) {
            throw new HttpError('Image upload failed. Please try again.', 422, ['image' => ['Upload failed.']]);
        }
        return $this->keepImage($file['tmp_name']);
    }

    /** Public hosts only (no redirects, pinned IP) so a link cannot reach the server's own network. */
    private function downloadImage(string $url): string
    {
        $p = parse_url($url);
        $scheme = strtolower((string) ($p['scheme'] ?? ''));
        $host = (string) ($p['host'] ?? '');
        $ip = $host === '' ? '' : gethostbyname($host);
        if (!in_array($scheme, ['http', 'https'], true)
            || !filter_var($ip, FILTER_VALIDATE_IP, FILTER_FLAG_NO_PRIV_RANGE | FILTER_FLAG_NO_RES_RANGE)) {
            throw new HttpError('ছবির লিংক সঠিক নয়।', 422);
        }
        $port = (int) ($p['port'] ?? ($scheme === 'https' ? 443 : 80));
        $body = '';
        $ch = curl_init($url);
        curl_setopt_array($ch, [
            CURLOPT_FOLLOWLOCATION => false,
            CURLOPT_PROTOCOLS => CURLPROTO_HTTP | CURLPROTO_HTTPS,
            CURLOPT_RESOLVE => ["{$host}:{$port}:{$ip}"],
            CURLOPT_TIMEOUT => 20,
            CURLOPT_WRITEFUNCTION => static function ($ch, string $chunk) use (&$body): int {
                $body .= $chunk;
                return strlen($body) > self::MAX_IMAGE_BYTES ? 0 : strlen($chunk);
            },
        ]);
        $ok = curl_exec($ch);
        $code = (int) curl_getinfo($ch, CURLINFO_RESPONSE_CODE);
        curl_close($ch);
        if (!$ok || $code !== 200) {
            throw new HttpError('লিংক থেকে ছবি নামানো যায়নি।', 422);
        }
        $tmp = tempnam(sys_get_temp_dir(), 'img');
        file_put_contents($tmp, $body);
        try {
            return $this->keepImage($tmp);
        } finally {
            if (is_file($tmp)) {
                unlink($tmp);
            }
        }
    }

    private function keepImage(string $tmp): string
    {
        if (filesize($tmp) > self::MAX_IMAGE_BYTES) {
            throw new HttpError('Image must be 3 MB or smaller.', 422, ['image' => ['Too large.']]);
        }
        $info = @getimagesize($tmp);
        $ext = self::IMAGE_TYPES[$info['mime'] ?? ''] ?? null;
        if ($ext === null) {
            throw new HttpError('Image must be a JPG, PNG or WebP file.', 422, ['image' => ['Unsupported type.']]);
        }

        $dir = base_path('public/uploads/products');
        if (!is_dir($dir) && !mkdir($dir, 0775, true) && !is_dir($dir)) {
            throw new HttpError('Could not save the image.', 500);
        }
        $name = bin2hex(random_bytes(12)) . '.' . $ext;
        if (!(is_uploaded_file($tmp) ? move_uploaded_file($tmp, $dir . '/' . $name) : copy($tmp, $dir . '/' . $name))) {
            throw new HttpError('Could not save the image.', 500);
        }

        return 'uploads/products/' . $name;
    }
}
