<?php $this->extend('partner.layouts.main'); ?>

<?php
$onCompanies = array_column($onCompanies ?? $companies, 'id');
$formProducts = array_map(static fn(array $p): array => [
    'id' => $p['id'], 'name' => $p['name'], 'company_id' => $p['company_id'], 'unit_type' => $p['unit_type'],
    'qty_per_unit' => $p['qty_per_unit'], 'price_pc' => $p['company_price_pc'],
    'price_mode' => $p['price_mode'], 'margin' => $p['dealer_margin'], 'sell_pc' => $p['dealer_price_pc'],
    'off' => !in_array((int) $p['company_id'], $onCompanies, true), // company switched off in Settings
], $products);
?>

<?php $this->section('topbar_actions'); ?>
<?php if ($companies !== []): ?>
<button type="button" class="btn btn-primary" data-lot-new>+ নতুন লট</button>
<?php endif; ?>
<?php $this->endSection(); ?>

<?php $this->section('content'); ?>
<p class="page-sub">প্রতিবার গুদামে যে চালান ঢোকে · চালানে কত, গুনে কত</p>
<div id="lotsApp"
     data-lots="<?= e(json_encode($lots, JSON_UNESCAPED_UNICODE)) ?>"
     data-companies="<?= e(json_encode($companies, JSON_UNESCAPED_UNICODE)) ?>"
     data-products="<?= e(json_encode($formProducts, JSON_UNESCAPED_UNICODE)) ?>"
     data-today="<?= date('Y-m-d') ?>">
    <div class="pd-chips" id="ltChips"></div>
    <div class="lt-list" id="ltList"></div>
    <div id="ltDrawer"></div>
</div>
<?php $this->endSection(); ?>
