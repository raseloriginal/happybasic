<?php $this->extend('partner.layouts.main'); ?>

<?php
use App\Support\Bn;

$p = $partner ?? [];
$onCount = count(array_filter($companies, static fn(array $c): bool => (int) $c['is_active'] === 1));
$colors = ['#1F5FD6', '#E0414B', '#0B7A40', '#7A3FD1', '#E59A12', '#C2325E'];
$fields = [
    ['name', 'ব্যবসার নাম', 'যেমন: চারঘাট ট্রেডার্স', true],
    ['owner_name', 'মালিকের নাম', 'যেমন: মো. রফিকুল ইসলাম', false],
    ['phone', 'মোবাইল (লগইন এই নম্বরে)', '01XXXXXXXXX', true],
    ['trade_license', 'ট্রেড লাইসেন্স নং', 'যেমন: TL-RAJ-2024-0912', false],
    ['address', 'গুদামের ঠিকানা', 'যেমন: চারঘাট বাজার, রাজশাহী', false],
];
?>

<?php $this->section('content'); ?>
<div class="st" id="settingsApp">
    <p class="page-sub">পার্টনারের সেটআপ · একবার ঠিক করলে সব পেজে কাজে লাগবে</p>

    <div class="st-wrap">
        <nav class="st-nav" aria-label="সেটিংসের ভাগ">
            <button type="button" aria-pressed="true"><span>🏢</span><span><b>ব্যবসার তথ্য</b><small>নাম, ঠিকানা, কোম্পানি</small></span></button>
        </nav>

        <div class="st-body">
            <form class="st-card" id="stInfo" novalidate>
                <h2>🏢 ব্যবসার তথ্য</h2>
                <div class="st-logo">
                    <label class="st-logo-box<?= !empty($p['logo_path']) ? ' has-img' : '' ?>">
                        <input type="file" name="logo" accept="image/jpeg,image/png,image/webp" hidden>
                        <?php if (!empty($p['logo_path'])): ?>
                            <img src="<?= e(url((string) $p['logo_path'])) ?>" alt="লোগো">
                        <?php else: ?>
                            <span>লোগো<br>আপলোড</span>
                        <?php endif; ?>
                    </label>
                    <span class="st-logo-t">
                        <b>ব্যবসার লোগো</b>
                        <small>মেমো, ইনভয়েস আর লেজার প্রিন্টে এই লোগো আর নাম যাবে · JPG/PNG, ৩ MB পর্যন্ত</small>
                        <?php if (!empty($p['logo_path'])): ?><button type="button" class="st-link" data-remove-logo>লোগো সরান</button><?php endif; ?>
                    </span>
                </div>
                <div class="st-fields">
                    <?php foreach ($fields as [$key, $label, $ph, $req]): ?>
                        <label class="st-f<?= $key === 'address' ? ' is-wide' : '' ?>"><span><?= e($label) ?><?= $req ? ' <i>*</i>' : '' ?></span>
                            <input name="<?= $key ?>" value="<?= e((string) ($p[$key] ?? '')) ?>" placeholder="<?= e($ph) ?>" <?= $key === 'phone' ? 'inputmode="tel"' : '' ?> autocomplete="off">
                            <small class="field-error" data-error-for="<?= $key ?>"></small>
                        </label>
                    <?php endforeach; ?>
                </div>
                <div class="st-foot">
                    <small>মোবাইল বদলালে পরের বার নতুন নম্বর দিয়ে লগইন করতে হবে</small>
                    <button type="submit" class="pd-save">✓ সেভ করুন</button>
                </div>
            </form>

            <section class="st-card">
                <div class="st-h"><h2>🏭 কোন কোম্পানির মাল রাখি</h2><span class="st-pill" data-on-count><?= Bn::digits($onCount) ?>টি চালু</span></div>
                <?php if ($companies === []): ?>
                    <p class="muted">কোনো কোম্পানি যুক্ত নেই। SR যোগ হলে কোম্পানি এখানে আসবে।</p>
                <?php else: ?>
                    <div class="st-cos">
                        <?php foreach ($companies as $i => $c): $on = (int) $c['is_active'] === 1; $col = $colors[$i % count($colors)]; ?>
                            <div class="st-co<?= $on ? '' : ' is-off' ?>">
                                <span class="st-av" style="background: <?= $col ?>1A; color: <?= $col ?>;"><?= e(mb_substr($c['name'], 0, 1)) ?></span>
                                <span class="st-co-t"><b><?= e($c['name']) ?></b><small><?= (int) $c['products'] ? e(Bn::digits((string) $c['products']) . 'টি পণ্য · ' . mb_strimwidth((string) $c['names'], 0, 42, '…')) : 'এখনো পণ্য নেই' ?></small></span>
                                <button type="button" class="st-sw" data-co="<?= (int) $c['id'] ?>" aria-pressed="<?= $on ? 'true' : 'false' ?>" aria-label="<?= e($c['name']) ?> চালু/বন্ধ"><span></span></button>
                            </div>
                        <?php endforeach; ?>
                    </div>
                    <small class="st-note">বন্ধ করলে নতুন লট যোগ করার সময় এই কোম্পানি দেখাবে না · আগের হিসাব, স্টক আর লেজার ঠিক থাকবে</small>
                <?php endif; ?>
            </section>
        </div>
    </div>
</div>
<?php $this->endSection(); ?>
