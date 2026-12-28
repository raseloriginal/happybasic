<?php

declare(strict_types=1);

namespace App\Controllers\Partner;

use App\Models\TripSettlement;
use App\Support\HttpError;
use Core\Request;
use Core\Response;

final class SettlementController extends PartnerController
{
    public function index(Request $request): Response
    {
        // Every unsettled trip (any date) + trips settled on the chosen day
        $date = min($this->dateQuery($request, 'date'), date('Y-m-d'));

        return $this->view('partner.settlements', [
            'title' => 'ভ্যানের হিসাব',
            'activeNav' => 'settlements',
            'date' => $date,
            'settlements' => TripSettlement::forPartner($this->partnerId(), $date, $date),
            'selected' => $this->intInput($request, 'trip'),
        ]);
    }

    public function approve(Request $request, int $id): Response
    {
        return $this->action(function () use ($request, $id): array {
            $res = TripSettlement::approve($this->partnerId(), $id, (int) $this->partner()['user_id'], [
                'cash_received' => $request->input('cash_received'),
                'returns' => (array) $request->input('returns', []),
                'missing_fix' => $request->input('missing_fix'),
                'damage_amount' => $request->input('damage_amount'),
                'damage_fix' => $request->input('damage_fix'),
                'damage_note' => $request->input('damage_note'),
                'damage_by_company' => (array) $request->input('damage_by_company', []),
                'sr_oc' => (array) $request->input('sr_oc', []),
                'sr_oc_reason' => (array) $request->input('sr_oc_reason', []),
            ]);
            $this->log(
                'Approved',
                'Settlement',
                "Partner settled trip #{$id}: cash ৳{$res['cash_received']}, restocked {$res['restocked_pcs']} pcs, damage ৳{$res['damage_amount']}, missing {$res['missing_pcs']} pcs, charged to DM ৳" . ($res['missing_charge'] + $res['damage_charge'])
            );
            \App\Services\Push::toUsers(\App\Services\Push::tripDsrUser($id), 'সেটেলমেন্ট অনুমোদিত', 'পার্টনার আপনার সেটেলমেন্ট কনফার্ম করেছেন।', ['type' => 'settlement']);
            return ['message' => 'সেটেলমেন্ট কনফার্ম হয়েছে: ' . \App\Support\Bn::money($res['cash_received'], true) . ' ক্যাশ, ' . \App\Support\Bn::num($res['restocked_pcs']) . ' পিস স্টকে ফেরত।'
                . ($res['missing_charge'] + $res['damage_charge'] > 0.004 ? ' DM-এর নামে লেখা হয়েছে ' . \App\Support\Bn::money($res['missing_charge'] + $res['damage_charge'], true) . '।' : '')];
        });
    }

    public function addExpense(Request $request, int $id): Response
    {
        return $this->action(function () use ($request, $id): array {
            $amount = $request->input('amount');
            $s = TripSettlement::addExpense($this->partnerId(), $id, (string) $request->input('type', ''), is_numeric($amount) ? (float) $amount : 0.0, $request->input('place'));
            $this->log('Created', 'Settlement', "Partner added a ৳{$amount} expense to trip #{$id}");

            return ['message' => 'খরচ যোগ হয়েছে।', 'settlement' => $s];
        });
    }

    public function deleteExpense(int $id, int $expense): Response
    {
        return $this->action(fn(): array => ['message' => 'খরচ মুছে ফেলা হয়েছে।', 'settlement' => TripSettlement::deleteExpense($this->partnerId(), $id, $expense)]);
    }

    public function sendBack(Request $request, int $id): Response
    {
        return $this->action(function () use ($request, $id): array {
            $note = trim((string) $request->input('note', ''));
            if ($note === '') {
                throw new HttpError('DM-কে কী ঠিক করতে হবে তা লিখুন।', 422, ['note' => ['প্রয়োজনীয়।']]);
            }
            TripSettlement::sendBack($this->partnerId(), $id, mb_substr($note, 0, 255));
            $this->log('Updated', 'Settlement', "Partner sent back settlement of trip #{$id}");
            \App\Services\Push::toUsers(\App\Services\Push::tripDsrUser($id), 'সেটেলমেন্ট ফেরত এসেছে', mb_substr($note, 0, 120), ['type' => 'settlement']);
            return ['message' => 'সেটেলমেন্ট হিসাব DM-এর কাছে ফেরত পাঠানো হয়েছে।'];
        });
    }
}
