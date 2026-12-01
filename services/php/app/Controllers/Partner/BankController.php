<?php

declare(strict_types=1);

namespace App\Controllers\Partner;

use App\Models\CompanyLedger;
use Core\Request;
use Core\Response;

/** Bank deposits: goods taken (lots) vs money given, per company and per lot. Saved via the company ledger. */
final class BankController extends PartnerController
{
    public function index(Request $request): Response
    {
        $id = $this->partnerId();
        $companies = array_map(static fn(array $c): array => $c + ['book' => CompanyLedger::book($id, $c['id'])], CompanyLedger::summary($id));
        $companyId = $this->intInput($request, 'company');
        if (!in_array($companyId, array_column($companies, 'id'), true)) {
            $companyId = $companies[0]['id'] ?? null;
        }

        return $this->view('partner.bank', [
            'title' => 'ব্যাংক জমা',
            'activeNav' => 'bank',
            'companies' => $companies,
            'companyId' => $companyId,
        ]);
    }
}
