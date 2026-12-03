<?php $this->extend('partner.layouts.main'); ?>

<?php
use App\Support\Bn;

// dues of trips still on the road are asked live (requests below); this list is for settled ones
$pending = array_values(array_filter($dues, static fn(array $d): bool => $d['state'] === 'pending' && $d['settled']));
$requests ??= [];
$waiting = array_values(array_filter($requests, static fn(array $r): bool => $r['status'] === 'pending'));
$tk = static fn(float $v): string => Bn::money($v, true);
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

    <?php if ($requests !== []): ?>
    <section class="dr" id="requests">
        <div class="dr-h">
            <b>🚚 ডেলিভারি থেকে বাকির অনুরোধ<?= $waiting !== [] ? ' · ' . Bn::digits((string) count($waiting)) . 'টি অপেক্ষায়' : '' ?></b>
            <small>DSR দোকানে মাল দিয়ে টাকা কম পেয়েছে · অনুমোদন দিলে বাকি থাকবে · না দিলে পুরো অর্ডার বাতিল, মাল ফেরত আনবে</small>
        </div>
        <?php foreach ($requests as $r): $warn = $r['over_limit'] || $r['too_old']; ?>
        <article class="dr-card is-<?= e($r['status']) ?><?= $r['status'] === 'rejected' && !$r['returned'] ? ' is-back' : '' ?>" data-dreq="<?= (int) $r['id'] ?>" data-shop="<?= e($r['shop']) ?>" data-paid="<?= e((string) $r['paid']) ?>">
            <div class="dr-top">
                <span class="dr-av"><?= e(mb_substr((string) $r['shop'], 0, 1)) ?></span>
                <span class="dr-who">
                    <b><?= e($r['shop']) ?></b>
                    <small><?= e(trim(($r['owner'] ? $r['owner'] . ' · ' : '') . ($r['address'] ?? ''))) ?> · DSR <?= e($r['dsr']) ?> · <?= e(Bn::digits($r['trip'])) ?><?= $r['srs'] ? ' · SR ' . e(implode(', ', $r['srs'])) : '' ?></small>
                </span>
                <span class="dr-due"><small>বাকি চাইছে</small><b><?= $tk($r['due']) ?></b></span>
            </div>
            <div class="dr-nums">
                <span><small>বিল</small><b><?= $tk($r['bill']) ?></b></span>
                <span><small>জমা দিল</small><b class="tone-ok"><?= $tk($r['paid']) ?></b></span>
                <span><small>আগের বাকি</small><b><?= $tk($r['prev_due']) ?></b></span>
                <span class="<?= $r['over_limit'] ? 'is-bad' : '' ?>"><small>অনুমোদন দিলে মোট</small><b><?= $tk($r['after']) ?></b><em>সীমা <?= $tk($r['limit']) ?></em></span>
            </div>
            <?php if ($warn && $r['status'] === 'pending'): ?>
                <p class="dr-warn">⚠ <?= $r['over_limit'] ? 'অনুমোদন দিলে দোকানের বাকির সীমা পার হবে।' : '' ?><?= $r['too_old'] ? ' সবচেয়ে পুরনো বাকি ' . Bn::digits((string) $r['oldest']) . ' দিনের — এখনো শোধ হয়নি।' : '' ?></p>
            <?php endif; ?>
            <details class="dr-items">
                <summary><?= Bn::digits((string) count($r['items'])) ?>টি পণ্য দেওয়া হয়েছে · দেখুন</summary>
                <?php foreach ($r['items'] as $it): ?>
                    <div><span><?= e($it['name']) ?> <small><?= e($it['company']) ?></small></span><span><?= e(Bn::digits($it['qty'])) ?></span><b><?= $tk($it['amount']) ?></b></div>
                <?php endforeach; ?>
            </details>
            <div class="dr-foot">
                <?php if ($r['status'] === 'pending'): ?>
                    <small><?= e(Bn::digits(date('h:i A', strtotime((string) $r['requested_at'])))) ?>-এ অনুরোধ এসেছে</small>
                    <button type="button" class="bk-no" data-dreq-reject>✕ না · মাল ফেরত</button>
                    <button type="button" class="bk-ok" data-dreq-approve>✓ বাকি অনুমোদন</button>
                <?php elseif ($r['status'] === 'approved'): ?>
                    <span class="dr-tag tone-box-ok">✓ অনুমোদন দেওয়া হয়েছে · <?= e(Bn::digits(date('h:i A', strtotime((string) $r['decided_at'])))) ?></span>
                <?php elseif (!$r['returned']): ?>
                    <span class="dr-tag tone-box-danger">✕ বাতিল · DSR এখনো মাল ফেরত আনেনি<?= $r['paid'] > 0 ? ' · দোকানকে ' . $tk($r['paid']) . ' ফেরত দেবে' : '' ?></span>
                <?php else: ?>
                    <span class="dr-tag">✕ বাতিল · মাল ফেরত এসেছে</span>
                <?php endif; ?>
            </div>
        </article>
        <?php endforeach; ?>
    </section>
    <?php endif; ?>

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
