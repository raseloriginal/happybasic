<?php

declare(strict_types=1);

namespace App\Controllers\Partner;

use App\Models\DeliveryMan;
use App\Support\HttpError;
use Core\Request;
use Core\Response;

final class DeliveryManController extends PartnerController
{
    /** Cards of every DM; the picked one shows attendance calendar and the month ledger (wage − advance − short …). */
    public function index(Request $request): Response
    {
        $pid = $this->partnerId();
        $month = \App\Models\DsrMonitor::validMonth((string) $request->query('month', date('Y-m')));
        $rows = \App\Models\DsrMonitor::overview($pid, $month);
        $wanted = (int) $request->query('dsr', 0);
        $sel = null;
        foreach ($rows as $r) {
            if ($r['id'] === $wanted) {
                $sel = $r;
            }
        }
        $sel ??= $rows[0] ?? null;
        $people = [];
        foreach (DeliveryMan::forPartner($pid) as $d) {
            $people[$d['id']] = $d;
        }

        return $this->view('partner.delivery-men', [
            'title' => 'ডেলিভারি ম্যান',
            'activeNav' => 'delivery-men',
            'month' => $month,
            'rows' => $rows,
            'sel' => $sel,
            'person' => $sel ? ($people[$sel['id']] ?? null) : null,
            'ledger' => $sel ? \App\Models\DsrMonitor::ledger($pid, $sel, $month) : [],
        ]);
    }

    public function store(Request $request): Response
    {
        return $this->action(function () use ($request): array {
            $dsr = DeliveryMan::present(DeliveryMan::create($this->partnerId(), $this->payload($request, true)));
            $this->log('Created', 'DSR', "Partner added DSR \"{$dsr['name']}\"");
            return ['message' => "DSR \"{$dsr['name']}\" যোগ করা হয়েছে।", 'dsr' => $dsr];
        });
    }

    public function update(Request $request, int $id): Response
    {
        return $this->action(function () use ($request, $id): array {
            $dsr = DeliveryMan::present(DeliveryMan::update($this->partnerId(), $id, $this->payload($request, false)));
            $this->log('Updated', 'DSR', "Partner updated DSR \"{$dsr['name']}\"");
            return ['message' => "DSR \"{$dsr['name']}\" হালনাগাদ করা হয়েছে।", 'dsr' => $dsr];
        });
    }

    public function photo(Request $request, int $id): Response
    {
        return $this->action(function () use ($request, $id): array {
            DeliveryMan::findOrFail($this->partnerId(), $id);
            $path = \App\Support\ImageUpload::store($request, 'photo', 'dsr', 160);

            $dsr = DeliveryMan::present(DeliveryMan::setPhoto($this->partnerId(), $id, $path));
            $this->log('Updated', 'DSR', "Partner updated photo of DSR \"{$dsr['name']}\"");
            return ['message' => "\"{$dsr['name']}\"-এর ছবি সংরক্ষিত হয়েছে।", 'dsr' => $dsr];
        });
    }

    public function status(Request $request, int $id): Response
    {
        return $this->action(function () use ($request, $id): array {
            $dsr = DeliveryMan::present(DeliveryMan::setStatus($this->partnerId(), $id, $this->statusFrom($request)));
            return ['message' => "DSR \"{$dsr['name']}\"-কে " . \App\Support\Bn::status($dsr['status']) . ' করা হয়েছে।', 'dsr' => $dsr];
        });
    }

    public function resetPassword(Request $request, int $id): Response
    {
        return $this->action(function () use ($request, $id): array {
            $data = $this->check($request, ['password' => $this->pinRule(true)], ['password.regex' => 'পিন ঠিক 4 সংখ্যার হবে।']);
            $row = DeliveryMan::resetPassword($this->partnerId(), $id, (string) $data['password']);
            $this->log('Updated', 'DSR', "Partner reset password of DSR \"{$row['name']}\"");
            return ['message' => "\"{$row['name']}\"-এর পাসওয়ার্ড রিসেট হয়েছে। নতুন পাসওয়ার্ডটি DSR-কে দিন।"];
        });
    }

    public function destroy(int $id): Response
    {
        return $this->action(function () use ($id): array {
            $row = DeliveryMan::delete($this->partnerId(), $id);
            $this->log('Deleted', 'DSR', "Partner deleted DSR \"{$row['name']}\"");
            return ['message' => "DSR \"{$row['name']}\"-কে মুছে ফেলা হয়েছে।"];
        });
    }

    /** @return array<string, mixed> */
    private function payload(Request $request, bool $creating): array
    {
        $rules = [
            'name' => 'required|string|max:120',
            'number' => 'required|string|max:30',
            'salary' => 'required|numeric',
            'daily_wage' => 'nullable|numeric',
        ];
        if ($creating) {
            $rules['password'] = $this->pinRule(true);
        }
        $data = $this->check($request, $rules);

        $salary = (float) $data['salary'];
        if ($salary < 0 || $salary > 9999999) {
            throw new HttpError('বেতন 0 থেকে 99,99,999-এর মধ্যে হতে হবে।', 422, ['salary' => ['সঠিক বেতন দিন।']]);
        }

        $wage = (float) ($data['daily_wage'] ?? 0);
        if ($wage < 0 || $wage > 999999) {
            throw new HttpError('দৈনিক মজুরি সঠিক নয়।', 422, ['daily_wage' => ['সঠিক দৈনিক মজুরি দিন।']]);
        }

        return [
            'name' => (string) $data['name'],
            'phone' => $this->phone($data),
            'salary' => round($salary, 2),
            'daily_wage' => round($wage, 2),
            'password' => $creating ? (string) $data['password'] : null,
            'status' => $creating ? 'active' : $this->statusFrom($request),
        ];
    }
}
