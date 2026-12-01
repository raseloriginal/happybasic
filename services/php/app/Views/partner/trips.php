<?php $this->extend('partner.layouts.main'); ?>

<?php
$extraProducts = array_map(static fn(array $p): array => [
    'id' => $p['id'], 'name' => $p['name'], 'company' => $p['company'], 'unit_type' => $p['unit_type'],
    'qty_per_unit' => $p['qty_per_unit'], 'stock_pcs' => $p['stock_pcs'],
], $products);
?>

<?php $this->section('content'); ?>
<div
    id="tripsApp"
    data-date="<?= e($date) ?>"
    data-trips="<?= e(json_encode($trips, JSON_UNESCAPED_UNICODE)) ?>"
    data-products="<?= e(json_encode($extraProducts, JSON_UNESCAPED_UNICODE)) ?>"
>
    <div class="ofd-head">
        <div class="ofd-head-main">
            <div class="ofd-steps" id="ofdSteps"></div>
            <div class="ofd-help"><span aria-hidden="true">👉</span><span><span class="muted small">এখন কী করবেন</span><b id="ofdHelp"></b></span></div>
        </div>
        <div class="ofd-head-side">
            <span class="ofd-sum" id="ofdSum"></span>
            <form method="GET" action="<?= e(url('/partner/trips')) ?>" data-spa-get>
                <input type="date" name="date" value="<?= e($date) ?>" class="select-input" aria-label="ডেলিভারি তারিখ" data-auto-submit>
            </form>
            <button type="button" class="btn btn-primary ofd-new" data-new-trip>+ নতুন ট্রিপ</button>
        </div>
    </div>

    <section class="ofd-grid" id="tripsGrid" aria-label="ট্রিপ"></section>

    <p class="ofd-foot">রওনা হলে স্টক থেকে নিজে কমে যায়। সন্ধ্যায় ভ্যান ফিরলে <a href="<?= e(url('/partner/settlements')) ?>">ভ্যানের হিসাব</a>-এ হিসাব তৈরি থাকবে।</p>
</div>

<!-- Load (মাল তুলুন) -->
<div class="modal-overlay" id="loadModal" aria-hidden="true">
    <div class="modal-panel modal-lg ofd-load" role="dialog" aria-modal="true" aria-labelledby="loadTitle">
        <div class="modal-head">
            <h2 id="loadTitle" class="section-title"></h2>
            <span class="ofd-load-tools">
                <span class="ofd-prog" id="loadProg"></span>
                <button type="button" class="btn btn-secondary btn-sm" id="loadTickAll">✓ সব তোলা হয়েছে</button>
                <button type="button" class="icon-btn" data-modal-close aria-label="বন্ধ করুন">
                    <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M18 6 6 18M6 6l12 12"/></svg>
                </button>
            </span>
        </div>
        <div class="modal-body ofd-load-body">
            <div class="ofd-srs">
                <div class="ofd-srs-head"><span>বাছাই করা SR</span><span>দোকান</span><span>মেমো</span><span>কার্টন</span><span>টাকা</span><span></span></div>
                <div id="loadSrs"></div>
            </div>
            <div class="ofd-items-head"><span>পণ্য</span><span>মেমো</span><span>ভ্যানে তোলা</span></div>
            <div class="ofd-items" id="loadItems"></div>
            <div class="ofd-add" id="loadAdd">
                <select id="extraProductSelect" class="select-input" aria-label="অতিরিক্ত পণ্য"></select>
                <input type="number" id="extraProductQty" class="select-input" min="1" step="1" placeholder="কার্টন" aria-label="কার্টন">
                <button type="button" class="btn btn-secondary" id="addExtraBtn">+ পণ্য যোগ</button>
            </div>
            <div class="ofd-diff" id="loadDiff" hidden></div>
        </div>
        <div class="modal-foot">
            <button type="button" class="btn btn-primary ofd-go" id="loadGo"></button>
        </div>
    </div>
</div>

<!-- New trip -->
<div class="modal-overlay" id="newTripModal" aria-hidden="true">
    <div class="modal-panel modal-lg" role="dialog" aria-modal="true" aria-labelledby="newTripModalTitle">
        <div class="modal-head">
            <h2 id="newTripModalTitle" class="section-title">🚚 নতুন ট্রিপ তৈরি করুন</h2>
            <button type="button" class="icon-btn" data-modal-close aria-label="বন্ধ করুন">
                <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M18 6 6 18M6 6l12 12"/></svg>
            </button>
        </div>
        <form id="newTripForm" class="modal-form">
            <div class="modal-body ofd-pick">
                <div class="ofd-pick-col">
                    <div class="ofd-pick-head"><span class="ofd-num">১</span><b>সেলসম্যান (SR)</b><span class="muted small">একাধিক নির্বাচন</span><span class="ofd-cnt" id="selectedSrCount">০টি নির্বাচিত</span><button type="button" class="btn btn-secondary btn-xs" id="srPickAll">সব বাছুন</button></div>
                    <label class="ofd-pick-date"><span class="muted small">মেমো তারিখ</span><input type="date" id="tripOrderDate" class="select-input" value="<?= date('Y-m-d') ?>"></label>
                    <div class="ofd-pick-list" id="srPickerList"></div>
                </div>
                <div class="ofd-pick-col">
                    <div class="ofd-pick-head"><span class="ofd-num">২</span><b>ডেলিভারিম্যান (DSR)</b></div>
                    <label class="ofd-pick-date"><span class="muted small">ডেলিভারি তারিখ</span><input type="date" id="tripDeliveryDate" class="select-input" value="<?= e(max($date, date('Y-m-d'))) ?>"></label>
                    <div class="ofd-pick-list" id="dsrPickerList"></div>
                </div>
            </div>
            <div class="modal-error" id="newTripError" hidden></div>
            <div class="modal-foot ofd-pick-foot">
                <span class="muted" id="newTripSum">কোনো SR বাছাই হয়নি</span>
                <button type="button" class="btn btn-secondary" data-modal-close>বাতিল</button>
                <button type="submit" class="btn btn-primary" id="createTripSubmitBtn">SR বাছুন</button>
            </div>
        </form>
    </div>
</div>
<?php $this->endSection(); ?>
