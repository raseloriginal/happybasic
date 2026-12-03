<?php

declare(strict_types=1);

namespace App\Controllers\Partner;

use App\Models\Due;
use App\Models\DueRequest;
use App\Support\Bn;
use Core\Request;
use Core\Response;

/** Unpaid orders: approve / goods taken back, then collected / undo. */
final class DueController extends PartnerController
{
    public function index(): Response
    {
        $id = $this->partnerId();
        $dues = Due::all($id);

        return $this->view('partner.dues', [
            'title' => 'বাকি',
            'activeNav' => 'dues',
            'dues' => $dues,
            'books' => Due::shopBooks($id, $dues),
            'settings' => Due::settings($id),
            'today' => Due::collectedToday($id),
            'requests' => DueRequest::forPartner($id),
        ]);
    }

    public function approve(int $id): Response
    {
        return $this->run('Approved', 'due approved', 'বাকি অনুমোদন হয়েছে।', fn(int $p, int $u): array => Due::approve($p, $id, $u));
    }

    public function collect(Request $request, int $id): Response
    {
        return $this->run('Updated', 'due collected', 'টাকা উত্তোলন সংরক্ষিত হয়েছে।', fn(int $p, int $u): array => Due::collect($p, $id, (float) $request->input('amount', 0), $u));
    }

    public function collectShop(Request $request, int $retailer): Response
    {
        return $this->run('Updated', 'shop paid', 'জমা সেভ হয়েছে।', fn(int $p, int $u): array => Due::collectShop(
            $p, $retailer, (float) $request->input('amount', 0), (string) $request->input('method', 'cash'), $u
        ));
    }

    public function takeBack(Request $request, int $id): Response
    {
        return $this->run('Updated', 'goods taken back', 'মাল ফেরত নেওয়া হয়েছে, স্টকে যোগ হয়েছে।', fn(int $p, int $u): array => Due::takeBack($p, $id, (array) $request->input('items', []), $u));
    }

    public function undo(int $id): Response
    {
        return $this->run('Updated', 'due step undone', 'আগের অবস্থায় ফেরানো হয়েছে।', fn(int $p, int $u): array => Due::undo($p, $id));
    }

    public function settings(Request $request): Response
    {
        return $this->action(function () use ($request): array {
            $d = $this->check($request, ['limit' => 'required|numeric', 'days' => 'required|numeric']);
            Due::saveSettings($this->partnerId(), (float) $d['limit'], (int) $d['days']);
            return ['message' => 'ডিফল্ট সীমা সংরক্ষিত হয়েছে।'];
        });
    }

    public function shopLimit(Request $request, int $retailer): Response
    {
        return $this->action(function () use ($request, $retailer): array {
            $d = $this->check($request, ['limit' => 'nullable|numeric']);
            $v = $d['limit'] ?? null;
            Due::saveShopLimit($this->partnerId(), $retailer, $v === null || $v === '' ? null : (float) $v);
            return ['message' => 'দোকানের সীমা সংরক্ষিত হয়েছে।'];
        });
    }

    /** GET /partner/due-requests — for the bell and the dues page. */
    public function requests(): Response
    {
        return $this->action(fn(): array => ['count' => DueRequest::pendingCount($this->partnerId())]
            + (isset($_GET['count']) ? [] : ['requests' => DueRequest::forPartner($this->partnerId())]));
    }

    public function approveRequest(int $id): Response
    {
        return $this->action(function () use ($id): array {
            $q = DueRequest::approve($this->partnerId(), $id, (int) $this->partner()['user_id']);
            $this->tellDsr($q, 'বাকি অনুমোদন হয়েছে', 'বাকি ' . Bn::money((float) $q['due']) . ' রাখা যাবে।');
            $this->log('Approved', 'Due', "Due request #{$id} approved (৳{$q['due']})");

            return ['message' => 'বাকি অনুমোদন হয়েছে। DSR-কে জানানো হয়েছে।'];
        });
    }

    public function rejectRequest(Request $request, int $id): Response
    {
        return $this->action(function () use ($request, $id): array {
            $note = trim((string) $request->input('note', ''));
            $q = DueRequest::reject($this->partnerId(), $id, (int) $this->partner()['user_id'], mb_substr($note, 0, 200));
            $back = (float) $q['paid'] > 0.004 ? ' দোকানকে ' . Bn::money((float) $q['paid']) . ' ফেরত দিন।' : '';
            $this->tellDsr($q, 'বাকি দেওয়া যাবে না — মাল ফেরত আনুন', 'দোকান থেকে সব মাল ভ্যানে ফেরত আনুন।' . $back . ($note !== '' ? " কারণ: {$note}" : ''));
            $this->log('Updated', 'Due', "Due request #{$id} refused, delivery cancelled");

            return ['message' => 'বাকি বাতিল হয়েছে। অর্ডার বাতিল করা হয়েছে, DSR-কে মাল ফেরত আনতে বলা হয়েছে।'];
        });
    }

    private function tellDsr(array $q, string $title, string $body): void
    {
        $shop = \Core\Database::getInstance()->fetch('SELECT name FROM retailers WHERE id = ?', [$q['retailer_id']])['name'] ?? '';
        \App\Services\Push::toUsers(\App\Services\Push::tripDsrUser((int) $q['trip_id']), $title, "{$shop}: {$body}", ['type' => 'due_request', 'retailer' => (int) $q['retailer_id']]);
        \App\Services\Push::publish(['partner:' . $this->partnerId()], 'due_request', []);
    }

    private function run(string $action, string $what, string $message, callable $task): Response
    {
        return $this->action(function () use ($action, $what, $message, $task): array {
            $row = $task($this->partnerId(), (int) $this->partner()['user_id']);
            $this->log($action, 'Due', "{$row['code']} ({$row['retailer']}): {$what}");
            return ['message' => $message];
        });
    }
}
