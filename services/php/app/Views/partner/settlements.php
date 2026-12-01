<?php $this->extend('partner.layouts.main'); ?>

<?php $this->section('topbar_actions'); ?>
<form method="GET" action="<?= e(url('/partner/settlements')) ?>" data-spa-get>
    <input type="date" name="date" value="<?= e($date) ?>" max="<?= date('Y-m-d') ?>" class="select-input" aria-label="সেটেল হওয়ার দিন" data-auto-submit>
</form>
<?php $this->endSection(); ?>

<?php $this->section('content'); ?>
<p class="page-sub">ভ্যান ফিরলে মাল, টাকা আর খরচ মিলিয়ে নিন</p>
<div id="settleApp"
     data-date="<?= e($date) ?>"
     data-selected="<?= (int) ($selected ?? 0) ?>"
     data-close-url="<?= e(url('/partner/day-closing?date=' . $date)) ?>"
     data-settlements="<?= e(json_encode($settlements, JSON_UNESCAPED_UNICODE)) ?>">
    <div class="stl-tabs" id="stlTabs" role="tablist" aria-label="ট্রিপ"></div>
    <div id="stlBody"></div>
    <section class="stl-day" id="stlDay"></section>
</div>
<?php $this->endSection(); ?>
