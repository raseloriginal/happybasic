<?php $this->extend('partner.layouts.main'); ?>

<?php
use App\Support\Bn;

$money = static fn(float $v): string => Bn::money(abs($v));
$look = static fn(float $n): array => $n > 0.004 ? ['⬆', 'বেশি দিয়েছি (অগ্রিম)', 'info'] : ($n < -0.004 ? ['⏳', 'এখনো দিতে হবে', 'danger'] : ['✓', 'পুরো শোধ', 'ok']);
$sel = null;
foreach ($companies as $c) {
    if ($c['id'] === $companyId) {
        $sel = $c;
    }
}
$methodIcon = ['bank' => '🏦', 'bkash' => '📱', 'cash' => '💵'];
$methodName = ['bank' => 'ব্যাংক', 'bkash' => 'বিকাশ', 'cash' => 'নগদ হাতে'];
$palette = ['#0F8A5F', '#1F5FD6', '#F57C00', '#7A3FD1', '#C2325E', '#E59A12'];
$dot = static fn(string $name): string => $palette[abs(crc32($name)) % count($palette)];
$formData = array_map(static fn(array $c): array => [
    'id' => $c['id'],
    'name' => $c['name'],
    'lots' => array_values(array_map(static fn(array $l): array => ['id' => $l['id'], 'code' => $l['code'], 'date' => Bn::date($l['date']), 'price' => $l['price'], 'due' => max(0, -$l['net'])], array_reverse($c['book']['lots']))),
], $companies);
?>

<?php $this->section('topbar_actions'); ?>
<?php if ($companies !== []): ?>
<button type="button" class="btn btn-primary btn-sm" data-bank-open>+ নতুন জমা</button>
<?php endif; ?>
<?php $this->endSection(); ?>

<?php $this->section('content'); ?>
<p class="page-sub">কোম্পানির মাল আর জমার হিসাব · কে কার কাছে কত পাবে</p>

<?php if ($companies === []): ?>
    <div class="empty-state"><p>আপনার অ্যাকাউন্টের সাথে এখনো কোনো কোম্পানি যুক্ত নেই।</p></div>
<?php else: ?>
<div class="bank-cos">
    <?php foreach ($companies as $c): $L = $look($c['book']['net']); ?>
        <a href="<?= e(url('/partner/bank?company=' . $c['id'])) ?>" class="bank-co<?= $c['id'] === $companyId ? ' is-active' : '' ?>">
            <span class="bank-co-bar" style="background: <?= e($dot($c['name'])) ?>"></span>
            <span class="bank-co-name"><b><?= e($c['name']) ?></b><span class="tone-<?= $L[2] ?>"><?= $L[1] ?></span></span>
            <b class="tabular tone-<?= $L[2] ?>"><?= $money($c['book']['net']) ?></b>
        </a>
    <?php endforeach; ?>
</div>

<?php $book = $sel['book']; $L = $look($book['net']); ?>
<section class="panel bank-main">
    <div class="bank-head"><h2 class="section-title"><?= e($sel['name']) ?> · হিসাব এক নজরে</h2><span class="bank-month"><?= e(Bn::monthYear()) ?></span></div>
    <div class="bank-eq">
        <div class="bank-eq-box"><span>📦 মাল নিয়েছি</span><b class="tabular"><?= $money($book['taken']) ?></b></div>
        <span class="bank-eq-op">−</span>
        <div class="bank-eq-box"><span>🏦 জমা দিয়েছি</span><b class="tabular"><?= $money($book['paid']) ?></b></div>
        <span class="bank-eq-op">=</span>
        <div class="bank-eq-box bank-eq-res tone-box-<?= $L[2] ?>"><span><?= $L[0] ?> <?= $L[1] ?></span><b class="tabular"><?= $money($book['net']) ?></b></div>
    </div>
    <div class="bank-note tone-box-<?= $L[2] ?>">💡
        <?php if ($book['net'] > 0.004): ?>আপনি <?= $money($book['net']) ?> বেশি দিয়েছেন। এই টাকা কোম্পানির কাছে আপনার অগ্রিম হিসেবে থাকবে, পরের লটের দাম থেকে কেটে যাবে।
        <?php elseif ($book['net'] < -0.004): ?>কোম্পানিকে আরও <?= $money($book['net']) ?> দিতে হবে। জমা দিলে “+ নতুন জমা” চাপুন।
        <?php else: ?>সব লটের টাকা ঠিক ঠিক দেওয়া হয়েছে। কিছু বাকি নেই।<?php endif; ?>
    </div>

    <?php if ($book['lots'] !== []): ?>
    <div class="bank-lots">
        <?php foreach (array_reverse($book['lots']) as $l): $LL = $look($l['net']); ?>
            <div class="bank-lot">
                <span><b class="mono"><?= e(Bn::digits($l['code'])) ?></b><span class="muted small"><?= e(Bn::date($l['date'])) ?></span></span>
                <span><span class="muted small">লটের দাম</span><b class="tabular"><?= $money($l['price']) ?></b></span>
                <span><span class="muted small">জমা</span><b class="tabular"><?= $money($l['paid']) ?></b></span>
                <span class="bank-tag tone-box-<?= $LL[2] ?>"><?= $l['net'] > 0.004 ? '+' . $money($l['net']) . ' অগ্রিম' : ($l['net'] < -0.004 ? $money($l['net']) . ' বাকি' : '✓ শোধ') ?></span>
            </div>
        <?php endforeach; ?>
    </div>
    <?php endif; ?>

    <div class="bank-ledger" id="bankLedger">
        <div class="bank-ledger-bar">
            <b>📒 লেজার</b>
            <span class="chip-row">
                <button type="button" class="chip is-active" data-bank-filter="all">সব</button>
                <button type="button" class="chip" data-bank-filter="lot">শুধু লট</button>
                <button type="button" class="chip" data-bank-filter="dep">শুধু জমা</button>
            </span>
        </div>
        <form class="bank-ledger-bar" method="GET" action="<?= e(url('/partner/company-ledger')) ?>">
            <b>📄 লেজার স্টেটমেন্ট</b>
            <input type="hidden" name="company" value="<?= (int) $sel['id'] ?>">
            <label>থেকে <input type="date" name="from" value="<?= date('Y-m-01') ?>"></label>
            <label>পর্যন্ত <input type="date" name="to" value="<?= date('Y-m-d') ?>"></label>
            <button type="submit" class="btn btn-secondary btn-sm">লেজার তৈরি করুন ›</button>
        </form>
        <div class="table-wrap">
            <table class="data-table">
                <thead><tr><th>তারিখ</th><th>বিবরণ</th><th class="text-right">মাল নিলাম (−)</th><th class="text-right">জমা দিলাম (+)</th><th class="text-right">ব্যালেন্স</th><th></th></tr></thead>
                <tbody>
                    <tr class="bank-open-row"><td class="tabular nowrap">শুরু</td><td><span class="muted">শুরুর ব্যালেন্স</span></td><td></td><td></td><td class="text-right tabular"><b>৳0</b></td><td></td></tr>
                    <?php foreach ($sel['book']['entries'] as $en): $LE = $look($en['net']); $isLot = $en['type_key'] === 'lot_purchase'; ?>
                        <tr data-kind="<?= $en['kind'] ?>">
                            <td class="tabular nowrap"><?= e(Bn::date($en['date'])) ?></td>
                            <td>
                                <div class="bank-desc">
                                    <span class="bank-ic tone-box-<?= $en['debit'] > 0 ? 'danger' : 'ok' ?>"><?= $isLot ? '📦' : ($en['type_key'] === 'payment' ? $methodIcon[$en['method']] : ($en['type_key'] === 'damage_claim' ? '⚠' : '✎')) ?></span>
                                    <span>
                                        <?php if ($isLot): ?>
                                            <b>লট এলো · <?= e(Bn::digits($en['lot'] ?? '')) ?></b><small class="muted">কোম্পানি মাল পাঠাল</small>
                                        <?php elseif ($en['type_key'] === 'payment'): ?>
                                            <b>জমা · <?= e($methodName[$en['method']]) ?></b><small class="muted"><?= $en['lot'] ? e(Bn::digits($en['lot'])) . '-এর জন্য' : e(Bn::digits($en['note'] ?? '')) ?></small>
                                        <?php else: ?>
                                            <b><?= e(Bn::status($en['type_key'])) ?></b><small class="muted"><?= e(Bn::digits($en['note'] ?? '')) ?></small>
                                        <?php endif; ?>
                                    </span>
                                </div>
                            </td>
                            <td class="text-right tabular is-danger"><?= $en['debit'] > 0 ? '−' . $money($en['debit']) : '' ?></td>
                            <td class="text-right tabular is-ok"><?= $en['credit'] > 0 ? '+' . $money($en['credit']) : '' ?></td>
                            <td class="text-right tabular"><strong class="tone-<?= $LE[2] ?>"><?= $money($en['net']) ?></strong><div class="cell-sub"><?= $en['net'] > 0.004 ? 'অগ্রিম' : ($en['net'] < -0.004 ? 'দিতে হবে' : 'শোধ') ?></div></td>
                            <td class="text-right"><?php if ($en['manual']): ?><button type="button" class="btn btn-danger-soft btn-xs" data-delete-ledger="<?= (int) $en['id'] ?>">মুছুন</button><?php endif; ?></td>
                        </tr>
                    <?php endforeach; ?>
                </tbody>
                <tfoot><tr><th colspan="2">মোট</th><th class="text-right tabular"><?= $money($book['taken']) ?></th><th class="text-right tabular"><?= $money($book['paid']) ?></th><th class="text-right tabular tone-<?= $L[2] ?>"><?= $money($book['net']) ?></th><th></th></tr></tfoot>
            </table>
        </div>
        <?php if ($book['entries'] === []): ?><div class="empty-state"><p>এখনো কোনো লেনদেন নেই।</p></div><?php endif; ?>
    </div>
</section>

<div class="modal-overlay" id="bankModal" aria-hidden="true">
    <div class="modal-panel" role="dialog" aria-modal="true" aria-labelledby="bankTitle">
        <div class="modal-head">
            <h2 id="bankTitle" class="section-title">🏦 নতুন জমা</h2>
            <button type="button" class="icon-btn" data-modal-close aria-label="বন্ধ করুন">
                <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M18 6 6 18M6 6l12 12"/></svg>
            </button>
        </div>
        <form id="bankForm" class="modal-form" novalidate data-companies="<?= e(json_encode($formData, JSON_UNESCAPED_UNICODE)) ?>" data-selected="<?= (int) $companyId ?>">
            <div class="modal-body bank-form">
                <div class="bank-step"><span class="bank-step-l">1. কোন কোম্পানি?</span><div class="chip-row" data-bank-cos></div></div>
                <div class="bank-step"><span class="bank-step-l">2. কোন লটের টাকা?</span><div class="bank-lot-pick" data-bank-lots></div></div>
                <div class="bank-step"><span class="bank-step-l">3. কীভাবে দিলেন?</span>
                    <div class="chip-row">
                        <button type="button" class="chip is-active" data-bank-method="bank">🏦 ব্যাংক</button>
                        <button type="button" class="chip" data-bank-method="bkash">📱 বিকাশ</button>
                        <button type="button" class="chip" data-bank-method="cash">💵 নগদ হাতে</button>
                    </div>
                </div>
                <label class="bank-step"><span class="bank-step-l">4. কত টাকা জমা দিলেন?</span><input name="amount" type="number" inputmode="decimal" min="0.01" step="0.01" placeholder="যেমন 105000" required></label>
                <div class="form-grid">
                    <div class="form-group"><label for="bk_date">তারিখ</label><input id="bk_date" name="date" type="date" value="<?= date('Y-m-d') ?>" max="<?= date('Y-m-d') ?>" required></div>
                    <div class="form-group"><label for="bk_note">রেফারেন্স (ঐচ্ছিক)</label><input id="bk_note" name="note" type="text" maxlength="180" placeholder="স্লিপ / TrxID"></div>
                </div>
                <div class="bank-result" data-bank-result></div>
            </div>
            <div class="modal-error" data-form-error hidden></div>
            <div class="modal-foot">
                <button type="button" class="btn btn-secondary" data-modal-close>বাতিল</button>
                <button type="submit" class="btn btn-primary" data-bank-save>জমা সেভ করুন</button>
            </div>
        </form>
    </div>
</div>
<?php endif; ?>
<?php $this->endSection(); ?>
