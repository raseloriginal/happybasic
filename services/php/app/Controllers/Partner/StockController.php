<?php

declare(strict_types=1);

namespace App\Controllers\Partner;

use App\Models\Product;
use App\Models\StockLedger;
use Core\Request;
use Core\Response;

/** স্টক: pick a company, then a product tab, and see that product's stock history (stock book). */
final class StockController extends PartnerController
{
    public function index(Request $request): Response
    {
        $pid = $this->partnerId();
        $companies = Product::companyOptions($pid);
        $all = Product::forPartner($pid);

        // A product link (?product=) decides the company; otherwise ?company=, else the first company that has products.
        $productId = $this->intInput($request, 'product');
        $picked = $productId !== null ? current(array_filter($all, static fn(array $p): bool => $p['id'] === $productId)) : false;
        $companyId = $picked ? $picked['company_id'] : $this->intInput($request, 'company');
        $ids = array_column($companies, 'id');
        if (!in_array($companyId, $ids, true)) {
            $withProducts = array_values(array_filter($ids, static fn(int $c): bool => array_filter($all, static fn(array $p): bool => $p['company_id'] === $c) !== []));
            $companyId = $withProducts[0] ?? ($ids[0] ?? null);
        }

        $products = array_values(array_filter($all, static fn(array $p): bool => $p['company_id'] === $companyId));
        $product = $picked && $picked['company_id'] === $companyId ? $picked : ($products[0] ?? null);

        return $this->view('partner.stock', [
            'title' => 'স্টক',
            'activeNav' => 'stock',
            'companies' => $companies,
            'companyId' => $companyId,
            'products' => $products,
            'book' => $product !== null ? StockLedger::forProduct($pid, $product['id']) : null,
        ]);
    }
}
