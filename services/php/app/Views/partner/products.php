<?php $this->extend('partner.layouts.main'); ?>

<?php $this->section('topbar_actions'); ?>
<?php if ($companies !== []): ?>
<button type="button" class="btn btn-secondary" data-prod-bulk>একসাথে অনেক পণ্য</button>
<button type="button" class="btn btn-primary" data-prod-new>+ নতুন পণ্য</button>
<?php endif; ?>
<?php $this->endSection(); ?>

<?php $this->section('content'); ?>
<p class="page-sub">কোন পণ্য বিক্রি হয় · দাম · লাভ · কার্টনে কত পিস</p>
<div id="productsApp"
     data-products="<?= e(json_encode($products, JSON_UNESCAPED_UNICODE)) ?>"
     data-companies="<?= e(json_encode($companies, JSON_UNESCAPED_UNICODE)) ?>"
     data-categories="<?= e(json_encode($categories, JSON_UNESCAPED_UNICODE)) ?>"
     data-units="<?= e(json_encode($unitTypes, JSON_UNESCAPED_UNICODE)) ?>">
    <?php if ($companies === []): ?>
        <div class="empty-state"><p>আপনার সাথে এখনো কোনো কোম্পানি যুক্ত নেই। অ্যাডমিনকে বলুন।</p></div>
    <?php else: ?>
    <div class="pd-tools">
        <label class="pd-search">
            <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true"><circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/></svg>
            <input type="search" placeholder="নাম বা বারকোড দিয়ে খুঁজুন" aria-label="পণ্য খুঁজুন" data-pd-q>
        </label>
        <div class="pd-chips" id="pdChips"></div>
    </div>
    <div class="pd-table">
        <div class="pd-row pd-head"><span></span><span>পণ্য</span><span>কেনা দর</span><span>বিক্রি দর</span><span>MRP</span><span>লাভ/পিস</span><span>অবস্থা</span></div>
        <div id="pdRows"></div>
    </div>
    <p class="muted small">বন্ধ করা পণ্য SR-এর অর্ডার তালিকায় দেখাবে না · স্টক বাড়ে <a href="<?= e(url('/partner/lots')) ?>">লট (মাল আসা)</a> থেকে</p>
    <?php endif; ?>
    <div id="pdDrawer"></div>
</div>
<?php $this->endSection(); ?>
