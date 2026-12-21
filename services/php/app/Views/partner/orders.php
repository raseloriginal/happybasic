<?php $this->extend('partner.layouts.main'); ?>

<?php $this->section('content'); ?>
<?php $f = $filters; ?>
<p class="page-sub">SR-রা যে মেমো করেছে · মার্কেটে পাঠানোর আগে দেখে নিন</p>
<div id="memoApp"
     data-orders="<?= e(json_encode($orders, JSON_UNESCAPED_UNICODE)) ?>"
     data-trips-url="<?= e(url('/partner/trips')) ?>"
     data-leaflet-css="<?= e(asset('vendor/leaflet/leaflet.css')) ?>" data-leaflet-js="<?= e(asset('vendor/leaflet/leaflet.js')) ?>" data-tiles-js="<?= e(asset('shared/js/map-tiles.js')) ?>">

    <div class="mm-filters">
        <form method="GET" action="<?= e(url('/partner/orders')) ?>" data-spa-get class="mm-dates">
            <label>থেকে<input type="date" name="from" value="<?= e($f['from']) ?>" class="pd-in" data-auto-submit></label>
            <label>পর্যন্ত<input type="date" name="to" value="<?= e($f['to']) ?>" class="pd-in" data-auto-submit></label>
        </form>
        <select class="pd-in" data-mm-sr aria-label="SR"><option value="">সব SR</option></select>
        <select class="pd-in" data-mm-co aria-label="কোম্পানি"><option value="">সব কোম্পানি</option></select>
        <label class="pd-search mm-q">
            <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true"><circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/></svg>
            <input type="search" placeholder="দোকান বা মেমো নম্বর" aria-label="দোকান বা মেমো নম্বর" data-mm-q>
        </label>
    </div>

    <div class="mm-bar">
        <div class="pd-chips" id="mmTabs"></div>
        <button type="button" class="btn btn-secondary" data-mm-summary>📦 সামারি</button>
        <span class="mm-view" role="group" aria-label="দেখার ধরন">
            <button type="button" class="is-on" data-view="list">☰ তালিকা</button>
            <button type="button" data-view="map">🗺 ম্যাপ</button>
        </span>
    </div>

    <section class="mm-list" id="mmList"></section>
    <section class="mm-map" id="mmMapWrap" hidden>
        <div class="mm-map-box"><div id="mmMap"></div><div class="mm-legend" id="mmLegend"></div></div>
        <aside class="mm-side" id="mmSide"></aside>
    </section>
</div>

<div class="modal-overlay" id="memoEditModal" aria-hidden="true">
    <div class="modal-panel modal-lg" role="dialog" aria-modal="true" aria-labelledby="memoEditTitle">
        <div class="modal-head">
            <h2 id="memoEditTitle" class="section-title">✏️ মেমো বদলান</h2>
            <button type="button" class="icon-btn" data-modal-close aria-label="বন্ধ করুন">
                <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M18 6 6 18M6 6l12 12"/></svg>
            </button>
        </div>
        <form id="memoEditForm" class="modal-form" novalidate>
            <div class="modal-body">
                <div class="me-row me-head"><span>পণ্য</span><span>পিস</span><span>দর / পিস</span><span class="r">মোট</span><span></span></div>
                <div id="memoEditRows"></div>
                <div class="me-add">
                    <select class="pd-in" id="memoEditAdd" aria-label="পণ্য যোগ করুন"><option value="">+ পণ্য যোগ করুন</option></select>
                    <b id="memoEditTotal" class="num"></b>
                </div>
            </div>
            <div class="modal-error" data-form-error hidden></div>
            <div class="modal-foot">
                <button type="button" class="btn btn-secondary" data-modal-close>বাতিল</button>
                <button type="submit" class="btn btn-primary" data-me-save>মেমো সেভ করুন</button>
            </div>
        </form>
    </div>
</div>
<div class="modal-overlay" id="memoSummaryModal" aria-hidden="true">
    <div class="modal-panel" role="dialog" aria-modal="true" aria-labelledby="memoSummaryTitle">
        <div class="modal-head">
            <h2 id="memoSummaryTitle" class="section-title">📦 ভ্যানে তোলার সামারি</h2>
            <button type="button" class="icon-btn" data-modal-close aria-label="বন্ধ করুন">✕</button>
        </div>
        <div class="modal-body">
            <p class="page-sub" id="memoSummarySub"></p>
            <div id="memoSummaryRows"></div>
        </div>
        <div class="modal-foot"><button type="button" class="btn btn-primary" data-mm-png>⬇ ছবি হিসেবে ডাউনলোড</button></div>
    </div>
</div>
<?php $this->endSection(); ?>
