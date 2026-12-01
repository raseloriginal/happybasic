<?php $this->extend('partner.layouts.main'); ?>

<?php
use App\Support\Bn;

$money = static fn(float $v): string => '৳' . Bn::digits(number_format($v, 0));
?>

<?php $this->section('content'); ?>
<div class="rs" id="rsApp"
     data-products="<?= e(json_encode($products, JSON_UNESCAPED_UNICODE)) ?>"
     data-companies="<?= e(json_encode($companies, JSON_UNESCAPED_UNICODE)) ?>"
     data-shops="<?= e(json_encode($shops, JSON_UNESCAPED_UNICODE)) ?>"
     data-markets="<?= e(json_encode($markets, JSON_UNESCAPED_UNICODE)) ?>">

    <div class="rs-top">
        <p class="page-sub">গুদাম থেকে সরাসরি বিক্রি · স্টক থেকে কমবে, বাকি থাকলে বাকি খাতায় উঠবে</p>
        <button type="button" class="rs-cust" data-open-shop>
            <span class="rs-cust-ic" data-cu-ic>🏪</span>
            <span><b data-cu-name>কাস্টমার বাছুন</b><small data-cu-sub>দোকান বা বাসার জন্য</small></span>
            <span class="rs-cust-ch">বদলান ›</span>
        </button>
    </div>

    <div class="rs-done" data-done hidden>
        <span class="rs-done-ic">✓</span>
        <span class="rs-done-t"><b data-done-amt></b><small data-done-sub></small><small class="rs-done-due" data-done-due></small></span>
        <span class="rs-done-act"><a class="rs-btn is-ghost" data-done-inv target="_blank" rel="noopener">🧾 ইনভয়েস প্রিন্ট</a><button type="button" class="rs-btn" data-again>＋ নতুন বিক্রি</button></span>
    </div>

    <section class="rs-card" data-sell>
        <div class="rs-chips" data-chips></div>
        <div class="rs-table">
            <div class="rs-row rs-head"><span>পণ্য</span><span>কার্টন/বস্তা</span><span>পিস</span><span>দাম/পিস</span><span>টাকা</span></div>
            <div data-rows></div>
        </div>
    </section>

    <div class="rs-bar" data-bar>
        <div class="rs-bar-t"><small data-cnt>০টি পণ্য · মোট</small><b data-total>৳০</b></div>
        <label class="rs-paid">জমা দিল ৳<input type="number" min="0" step="1" inputmode="numeric" data-paid value="0"></label>
        <div class="rs-bar-d"><small data-due-l>বাকি</small><b data-due>৳০</b></div>
        <button type="button" class="rs-sell" data-sell-btn disabled>✓ বিক্রি করুন</button>
    </div>

    <?php if ($today !== []): ?>
        <section class="rs-card rs-today">
            <div class="rs-h"><h2>আজকের রেডি সেল</h2><small><?= Bn::digits((string) count($today)) ?>টি · <?= $money(array_sum(array_column($today, 'total'))) ?></small></div>
            <?php foreach ($today as $t): $due = (float) $t['due']; ?>
                <a class="rs-trow" href="<?= e(url('/partner/ready-sell/' . $t['id'] . '/invoice')) ?>" target="_blank" rel="noopener">
                    <b><?= e(Bn::digits($t['sale_code'])) ?></b>
                    <span><?= e($t['customer_name']) ?> · <?= e(Bn::digits(date('h:i A', strtotime((string) $t['created_at'])))) ?></span>
                    <b><?= $money((float) $t['total']) ?></b>
                    <span class="rs-tag <?= $due > 0 ? 'is-due' : 'is-paid' ?>"><?= $due > 0 ? 'বাকি ' . $money($due) : 'নগদ' ?></span>
                    <span class="rs-trow-p">🧾</span>
                </a>
            <?php endforeach; ?>
        </section>
    <?php endif; ?>

    <div class="stl-drawer rs-pop" data-pop hidden>
        <div class="stl-scrim" data-close-pop></div>
        <div class="bk-dialog rs-dialog" role="dialog" aria-modal="true" aria-labelledby="rsPopT">
            <div class="rs-pop-h">
                <span class="rs-cust-ic" data-pop-ic>🏪</span>
                <span><b id="rsPopT" data-pop-t>কাস্টমার বাছুন</b><small data-pop-sub>কার কাছে বিক্রি হচ্ছে</small></span>
                <button type="button" class="rs-x" data-close-pop aria-label="বন্ধ">✕</button>
            </div>
            <div class="rs-pop-list" data-view="list">
                <input type="search" class="rs-q" data-q placeholder="🔍  নাম বা ফোন নম্বর লিখুন" autocomplete="off">
                <div class="rs-pop-act">
                    <button type="button" class="rs-btn is-ghost" data-home>🏠 বাসার জন্য</button>
                    <button type="button" class="rs-btn is-ghost" data-new-shop>＋ নতুন দোকান</button>
                </div>
                <small class="rs-pop-cnt" data-shop-cnt></small>
                <div class="rs-shops" data-shops></div>
            </div>
            <form class="rs-pop-new" data-view="new" hidden novalidate>
                <div class="rs-nf-prev"><span class="rs-av" data-nf-ini>?</span><span><b data-nf-n>নতুন দোকান</b><small data-nf-sub>নাম আর মার্কেট দিন</small></span></div>
                <label class="st-f"><span>🏪 দোকানের নাম <i>*</i></span><input name="name" placeholder="যেমন: সোনালী স্টোর" autocomplete="off"></label>
                <div class="rs-two">
                    <label class="st-f"><span>👤 দোকানদার</span><input name="owner" placeholder="নাম" autocomplete="off"></label>
                    <label class="st-f"><span>📞 ফোন</span><input name="phone" type="tel" inputmode="tel" placeholder="01XXXXXXXXX" autocomplete="off"></label>
                </div>
                <label class="st-f"><span>📍 কোন মার্কেট? <i>*</i></span><input name="address" placeholder="যেমন: চারঘাট বাজার" autocomplete="off"></label>
                <div class="rs-mkts" data-mkts></div>
                <small class="rs-note">ম্যাপে আপাতত অফিসের জায়গায় বসবে · SR প্রথমবার গেলে আসল লোকেশন ঠিক করবে</small>
                <div class="rs-pop-f"><button type="button" class="rs-btn is-ghost" data-back>‹ পেছনে</button><button type="submit" class="rs-btn">✓ যোগ করে বাছুন</button></div>
            </form>
        </div>
    </div>
</div>
<?php $this->endSection(); ?>
