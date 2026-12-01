<?php

declare(strict_types=1);

namespace App\Controllers\Partner;

use App\Models\Damage;
use Core\Request;
use Core\Response;

/** Damage history by day and company; credited to the company ledger on settlement approval. */
final class DamageController extends PartnerController
{
    public function index(Request $request): Response
    {
        $id = $this->partnerId();
        $date = min($this->dateQuery($request, 'date'), date('Y-m-d'));
        $companies = Damage::companies($id);
        $companyId = $this->intInput($request, 'company');
        if ($companyId !== null && !in_array($companyId, array_column($companies, 'id'), true)) {
            $companyId = null;
        }

        return $this->view('partner.damage', [
            'title' => 'ড্যামেজ',
            'activeNav' => 'damage',
            'date' => $date,
            'companies' => $companies,
            'companyId' => $companyId,
            'trips' => Damage::day($id, $date, $companyId),
            'pending' => Damage::pending($id, $companyId),
            'claimed' => Damage::claimedThisMonth($id, $companyId),
        ]);
    }
}
