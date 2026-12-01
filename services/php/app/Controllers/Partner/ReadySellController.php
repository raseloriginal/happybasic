<?php

declare(strict_types=1);

namespace App\Controllers\Partner;

use App\Models\Product;
use App\Models\ReadySale;
use App\Support\HttpError;
use Core\Database;
use Core\Request;
use Core\Response;

/** Ready sale from the godown: pick shop (or home), products, price, paid → invoice. */
final class ReadySellController extends PartnerController
{
    public function index(): Response
    {
        $pid = $this->partnerId();

        return $this->view('partner.ready-sell', [
            'title' => 'রেডি সেল',
            'activeNav' => 'ready-sell',
            'products' => ReadySale::products($pid),
            'companies' => Product::companyOptions($pid, true),
            'shops' => ReadySale::shops($pid, ''),
            'markets' => ReadySale::markets($pid),
            'today' => Database::getInstance()->fetchAll(
                'SELECT id, sale_code, customer_name, total, paid, due, created_at FROM ready_sales WHERE partner_id = ? AND sale_date = ? ORDER BY id DESC',
                [$pid, date('Y-m-d')]
            ),
        ]);
    }

    /** GET /partner/ready-sell/shops?q= */
    public function shops(Request $request): Response
    {
        return $this->json(['ok' => true, 'shops' => ReadySale::shops($this->partnerId(), (string) $request->input('q', ''))]);
    }

    /** POST /partner/ready-sell/shops */
    public function storeShop(Request $request): Response
    {
        return $this->action(function () use ($request): array {
            $data = $this->check($request, [
                'name' => 'required|string|max:150',
                'owner' => 'nullable|string|max:150',
                'phone' => 'nullable|string|max:30',
                'address' => 'required|string|max:255',
            ], ['name.required' => 'দোকানের নাম দিন।', 'address.required' => 'কোন মার্কেট লিখুন বা বাছুন।']);
            $shop = ReadySale::createShop($this->partnerId(), $data);
            $this->log('Created', 'Retailer', "Partner added shop {$shop['name']} at the godown");

            return ['message' => $shop['name'] . ' যোগ হলো।', 'shop' => $shop];
        });
    }

    /** POST /partner/ready-sell  {retailer_id|null, customer_name, items:{product_id:{pcs, rate}}, paid} */
    public function store(Request $request): Response
    {
        return $this->action(function () use ($request): array {
            $items = [];
            foreach ((array) $request->input('items', []) as $pid => $it) {
                $pcs = (int) ($it['pcs'] ?? 0);
                if ($pcs > 0 && is_numeric($pid)) {
                    $items[(int) $pid] = ['pcs' => $pcs, 'rate' => (float) ($it['rate'] ?? 0)];
                }
            }
            $rid = $this->intInput($request, 'retailer_id');
            $name = trim((string) $request->input('customer_name', ''));
            if ($rid === null && $name === '') {
                $name = 'বাসার জন্য';
            }
            $paid = $request->input('paid');
            if (!is_numeric($paid)) {
                throw new HttpError('কত টাকা জমা দিল লিখুন।', 422);
            }
            $sale = ReadySale::sell($this->partnerId(), (int) $this->partner()['user_id'], [
                'retailer_id' => $rid, 'customer_name' => mb_substr($name, 0, 150), 'items' => $items, 'paid' => (float) $paid,
            ]);
            $this->log('Created', 'Ready sale', "Partner sold {$sale['code']} from the godown");

            return ['message' => 'বিক্রি হয়েছে।', 'sale' => $sale + ['invoice' => url('/partner/ready-sell/' . $sale['id'] . '/invoice')]];
        });
    }

    /** GET /partner/ready-sell/{id}/invoice — A4, office + customer copy */
    public function invoice(int $id): Response
    {
        return $this->view('partner.ready-sell-invoice', ReadySale::invoice($this->partnerId(), $id) + [
            'partner' => Database::getInstance()->fetch('SELECT * FROM partners WHERE id = ?', [$this->partnerId()]),
        ]);
    }
}
