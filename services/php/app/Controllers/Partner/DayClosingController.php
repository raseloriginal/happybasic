<?php

declare(strict_types=1);

namespace App\Controllers\Partner;

use App\Models\DayClosing;
use Core\Request;
use Core\Response;

final class DayClosingController extends PartnerController
{
    public function index(Request $request): Response
    {
        $date = $this->dateQuery($request, 'date');

        return $this->view('partner.day-closing', [
            'title' => 'ডে-ক্লোজিং',
            'activeNav' => 'day-closing',
            'date' => $date,
            'closing' => DayClosing::forDate($this->partnerId(), $date),
            'lock' => DayClosing::lock($this->partnerId(), $date),
        ]);
    }

    public function close(Request $request): Response
    {
        return $this->action(function () use ($request): array {
            $date = $this->dateInput($request, 'date');
            DayClosing::close($this->partnerId(), $date, (string) $request->input('fix', 'none'), (int) $this->partner()['user_id'], (string) $request->input('fix_over', ''));
            $this->log('Updated', 'Day Closing', "Partner closed {$date}");

            return ['message' => 'আজকের দিন বন্ধ হয়েছে।'];
        });
    }

    public function reopen(Request $request): Response
    {
        return $this->action(function () use ($request): array {
            $date = $this->dateInput($request, 'date');
            DayClosing::reopen($this->partnerId(), $date);
            $this->log('Updated', 'Day Closing', "Partner reopened {$date}");

            return ['message' => 'দিন আবার খোলা হয়েছে।'];
        });
    }
}
