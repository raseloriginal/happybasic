<?php

declare(strict_types=1);

namespace App\Controllers\Partner;

use App\Models\Order;
use App\Models\Product;
use App\Support\Bn;
use Core\Database;
use Core\Request;
use Core\Response;

final class OrderController extends PartnerController
{
    private const STATUSES = ['pending', 'assigned', 'delivered', 'due', 'partial', 'cancelled'];

    public function index(Request $request): Response
    {
        $pid = $this->partnerId();
        $from = $this->dateQuery($request, 'from');
        $to = $this->dateQuery($request, 'to', $from);
        if ($to < $from) {
            [$from, $to] = [$to, $from];
        }
        $status = (string) $request->input('status', '');
        $filters = [
            'from' => $from,
            'to' => $to,
            'sr_id' => $this->intInput($request, 'sr'),
            'company_id' => $this->intInput($request, 'company'),
            'status' => in_array($status, self::STATUSES, true) ? $status : null,
        ];
        $orders = Order::forPartner($pid, $filters);
        $active = array_filter($orders, static fn(array $o): bool => $o['status_key'] !== 'cancelled');

        return $this->view('partner.orders', [
            'title' => 'মেমো',
            'activeNav' => 'orders',
            'filters' => $filters,
            'statuses' => self::STATUSES,
            'orders' => $orders,
            'totals' => [
                'count' => count($active),
                'value' => array_sum(array_column($active, 'sr_total')),
                'oc' => array_sum(array_column($active, 'oc')),
            ],
            'srs' => Database::getInstance()->fetchAll(
                'SELECT id, name FROM salesmen WHERE partner_id = ? AND deleted_at IS NULL ORDER BY name',
                [$pid]
            ),
            'companies' => Product::companyOptions($pid),
        ]);
    }

    public function cancel(int $id): Response
    {
        return $this->action(function () use ($id): array {
            $o = Order::partnerCancel($this->partnerId(), $id);
            $this->log('Updated', 'Order', "Partner cancelled memo {$o['order_code']}");

            return ['message' => 'মেমো ' . Bn::digits($o['order_code']) . ' বাতিল করা হয়েছে।'];
        });
    }
    public function catalog(int $id): Response
    {
        return $this->action(fn(): array => ['products' => Order::partnerCatalog($this->partnerId(), $id)]);
    }

    public function update(Request $request, int $id): Response
    {
        return $this->action(function () use ($request, $id): array {
            $items = [];
            foreach ((array) $request->input('items', []) as $it) {
                if (is_array($it)) {
                    $items[] = ['product_id' => (int) ($it['product_id'] ?? 0), 'pcs' => (int) ($it['pcs'] ?? 0), 'total' => (float) ($it['total'] ?? -1)];
                }
            }
            $res = Order::partnerEdit($this->partnerId(), $id, $items);
            $this->log('Updated', 'Order', "Partner edited memo {$res['order']['code']}");

            return ['message' => 'মেমো ' . Bn::digits($res['order']['code']) . ' সেভ হয়েছে।' . ($res['warnings'] ? ' স্টকে কম আছে: ' . implode(' ', $res['warnings']) : '')];
        });
    }

    public function deleteReadySale(int $id): Response
    {
        return $this->action(function () use ($id): array {
            $o = \App\Models\DsrDelivery::partnerDeleteReadySale($this->partnerId(), $id);
            $this->log('Deleted', 'Order', "Partner deleted DSR ready sale {$o['order_code']}");
            \App\Services\Push::publish(["partner:{$this->partnerId()}"], 'order');

            return ['message' => 'Ready Sale ' . Bn::digits($o['order_code']) . ' মুছে ফেলা হয়েছে, মাল ভ্যানে ফেরত গেছে।'
                . ($o['sent_back'] ? ' ট্রিপের হিসাব ডেলিভারি ম্যানের কাছে আবার জমা দেওয়ার জন্য ফেরত গেছে।' : '')];
        });
    }

    public function restore(int $id): Response
    {
        return $this->action(function () use ($id): array {
            $o = Order::partnerRestore($this->partnerId(), $id);
            $this->log('Updated', 'Order', "Partner restored memo {$o['order_code']}");

            return ['message' => 'মেমো ' . Bn::digits($o['order_code']) . ' আবার অপেক্ষমান করা হয়েছে।'];
        });
    }

    public function destroy(int $id): Response
    {
        return $this->action(function () use ($id): array {
            $o = Order::partnerDelete($this->partnerId(), $id);
            $this->log('Deleted', 'Order', "Partner deleted memo {$o['order_code']}");

            return ['message' => 'মেমো ' . Bn::digits($o['order_code']) . ' মুছে ফেলা হয়েছে।'];
        });
    }
}
