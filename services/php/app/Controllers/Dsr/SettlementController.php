<?php

declare(strict_types=1);

namespace App\Controllers\Dsr;

use App\Models\TripSettlement;
use Core\Request;
use Core\Response;

final class SettlementController extends DsrController
{
    public function index(): Response
    {
        $trip = $this->viewTrip();

        return $this->view('dsr.settlement', [
            'title' => 'সেটেলমেন্ট',
            'activeNav' => 'settlement',
            'trip' => $trip,
            'selectedDate' => $this->viewDate($trip),
            'settlement' => $trip ? TripSettlement::compute($trip['id']) : null,
        ]);
    }

    public function submit(Request $request): Response
    {
        return $this->action(function () use ($request): array {
            $note = trim((string) $request->input('note', ''));
            $res = TripSettlement::submit(
                $this->dsr(),
                array_map('intval', (array) $request->input('notes', [])),
                $note !== '' ? $note : null
            );
            $this->log('Updated', 'DSR submitted settlement, counted ৳' . $res['counted'] . ' (diff ' . $res['diff'] . ')');
            $status = $res['diff'] < 0
                ? \App\Support\Bn::money(abs((float) $res['diff'])) . ' কম'
                : ($res['diff'] > 0 ? \App\Support\Bn::money((float) $res['diff']) . ' বেশি' : 'মিলেছে');
            // tell the partner: the settlements page opens the trip at once
            $dsr = $this->dsr();
            $partner = \Core\Database::getInstance()->fetch('SELECT user_id FROM partners WHERE id = ?', [$dsr['partner_id']]);
            $body = "{$dsr['name']} ভ্যানের হিসাব জমা দিয়েছে · ক্যাশ {$status}";
            \App\Services\Push::toUsers([(int) ($partner['user_id'] ?? 0)], 'ভ্যানের হিসাব জমা হয়েছে', $body, ['type' => 'settlement']);
            \App\Services\Push::publish(['partner:' . $dsr['partner_id']], 'settlement', ['body' => $body]);

            return ['message' => "সেটেলমেন্ট পার্টনারের যাচাইয়ের জন্য জমা হয়েছে (ক্যাশ {$status})।"];
        });
    }
}
