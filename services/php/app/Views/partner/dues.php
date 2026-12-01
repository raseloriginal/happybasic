<?php $this->extend('partner.layouts.main'); ?>

<?php
use App\Support\Bn;

$pending = array_values(array_filter($dues, static fn(array $d): bool => $d['state'] === 'pending'));
?>

<?php $this->section('topbar_actions'); ?>
<button type="button" class="btn btn-secondary btn-sm" data-modal-open="dueSettingsModal">⚙ নিয়ম</button>
<button type="button" class="btn btn-primary" data-bk-pay>জমা নিন</button>
<?php $this->endSection(); ?>

<?php $this->section('content'); ?>
<p class="page-sub">প্রতিটা দোকানের চলমান খাতা · মেমোতে বাড়ে, জমায় কমে</p>
<div id="duesApp"
     data-dues="<?= e(json_encode($dues, JSON_UNESCAPED_UNICODE)) ?>"
     data-books="<?= e(json_encode($books, JSON_UNESCAPED_UNICODE)) ?>"
     data-days="<?= (int) $settings['days'] ?>"
     data-today="<?= e(json_encode($today)) ?>">
    <section class="mm-kpis" id="bkKpis"></section>

    <?php if ($pending !== []): ?>
    <section class="bk-req">
        <b class="bk-req-h">অনুমোদনের অপেক্ষায় · <?= Bn::digits(count($pending)) ?>টি বাকি</b>
        <?php foreach ($pending as $d): ?>
        <div class="bk-req-row" data-due="<?= (int) $d['id'] ?>">
            <span class="bk-req-t">
                <b><?= e($d['retailer']) ?> চাইছে <?= e(Bn::money($d['remaining'], true)) ?> বাকি</b>
                <small>মেমো <?= e(Bn::digits($d['code'])) ?> · DM <?= e($d['dsr']) ?> · দোকানে মোট <?= e(Bn::money($d['shop_total'], true)) ?> · সীমা <?= e(Bn::money($d['limit'], true)) ?></small>
                <?php if ($d['over_limit'] || $d['overdue']): ?><small class="tone-danger"><b><?= $d['over_limit'] ? '⚠ অনুমোদন দিলে সীমা পার হবে' : '' ?><?= $d['overdue'] ? ' ⚠ পুরনো বাকি শোধ হয়নি' : '' ?></b></small><?php endif; ?>
            </span>
            <?php if ($d['settled']): ?><button type="button" class="bk-no" data-due-return>না · মাল ফেরত</button><?php endif; ?>
            <button type="button" class="bk-ok" data-due-approve>অনুমোদন</button>
        </div>
        <?php endforeach; ?>
    </section>
    <?php endif; ?>

    <div class="bk-grid">
        <section class="bk-shops"><div class="bk-shops-h">দোকান · বেশি ঝুঁকি উপরে</div><div id="bkShops"></div></section>
        <section class="bk-book" id="bkBook"></section>
    </div>
    <p class="bk-rule">নিয়ম · সীমার মধ্যে বাকি নিজে চলে · সীমা পার হলে বা <?= Bn::digits($settings['days']) ?> দিনের বেশি পুরনো বাকি থাকলে পার্টনারের অনুমোদন লাগে · জমা সবসময় সবচেয়ে পুরনো বাকি থেকে কাটে</p>
    <div id="bkPay"></div>
</div>

<?php foreach ([
    ['dueSettingsModal', 'dueSettingsForm', 'বাকির নিয়ম', '<div class="form-grid"><div class="form-group"><label for="due_def_limit">প্রতি দোকানের সীমা (৳)</label><input id="due_def_limit" name="limit" type="number" min="0" step="0.01" required value="' . e((string) $settings['limit']) . '"></div><div class="form-group"><label for="due_def_days">সর্বোচ্চ কত দিন</label><input id="due_def_days" name="days" type="number" min="1" max="365" required value="' . $settings['days'] . '"></div></div>'],
    ['dueLimitModal', 'dueLimitForm', 'দোকানের সীমা', '<div class="form-group"><label for="due_shop_limit">সীমা (৳) — খালি রাখলে সাধারণ নিয়ম</label><input id="due_shop_limit" name="limit" type="number" min="0" step="0.01"></div>'],
    ['dueReturnModal', 'dueReturnForm', 'মাল ফেরত', '<div id="dueReturnItems"></div><p class="small">ফেরত মালের দাম <b id="dueReturnValue" class="tabular"></b></p>'],
] as [$mid, $fid, $mtitle, $body]): ?>
<div class="modal-overlay" id="<?= $mid ?>" aria-hidden="true">
    <div class="modal-panel" role="dialog" aria-modal="true">
        <div class="modal-head">
            <div><h2 class="section-title"><?= $mtitle ?></h2><p class="section-subtitle" data-due-name></p></div>
            <button type="button" class="icon-btn" data-modal-close aria-label="বন্ধ করুন"><svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M18 6 6 18M6 6l12 12"/></svg></button>
        </div>
        <form id="<?= $fid ?>" class="modal-form" novalidate>
            <div class="modal-body"><?= $body ?></div>
            <div class="modal-error" data-form-error hidden></div>
            <div class="modal-foot"><button type="button" class="btn btn-secondary" data-modal-close>বন্ধ</button><button type="submit" class="btn btn-primary">সংরক্ষণ করুন</button></div>
        </form>
    </div>
</div>
<?php endforeach; ?>
<?php $this->endSection(); ?>
