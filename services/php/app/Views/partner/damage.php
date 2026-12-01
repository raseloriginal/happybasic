<?php $this->extend('partner.layouts.main'); ?>

<?php
use App\Support\Bn;

$money = static fn(float $v): string => Bn::money($v, true);
$link = static fn(string $d, ?int $c): string => url('/partner/damage?date=' . $d . ($c ? '&company=' . $c : ''));
$isToday = $date >= date('Y-m-d');
$dayTotal = (float) array_sum(array_column($trips, 'amount'));
$dayShops = (int) array_sum(array_column($trips, 'shops'));
$pendingTotal = (float) array_sum(array_column($pending, 'amount'));
$coName = $companyId ? (array_column($companies, 'name', 'id')[$companyId] ?? '') : 'সব কোম্পানি';
$palette = ['#1F5FD6', '#F57C00', '#0F8A5F', '#7A3FD1', '#C2325E', '#E59A12'];
$dot = static fn(string $name): string => $palette[abs(crc32($name)) % count($palette)];
?>

<?php $this->section('topbar_actions'); ?>
<div class="damage-day-nav">
    <a href="<?= e($link(date('Y-m-d', strtotime($date . ' -1 day')), $companyId)) ?>" class="icon-btn" aria-label="আগের দিন">‹</a>
    <form method="GET" action="<?= e(url('/partner/damage')) ?>" data-spa-get class="dmg-day">
        <?php if ($companyId): ?><input type="hidden" name="company" value="<?= (int) $companyId ?>"><?php endif; ?>
        <b>📅 <?= e(Bn::date($date)) ?><?= $isToday ? ' · আজ' : '' ?></b>
        <input type="date" name="date" value="<?= e($date) ?>" max="<?= date('Y-m-d') ?>" aria-label="তারিখ বাছুন" data-auto-submit>
    </form>
    <?php if ($isToday): ?>
        <span class="icon-btn is-disabled" aria-hidden="true">›</span>
    <?php else: ?>
        <a href="<?= e($link(date('Y-m-d', strtotime($date . ' +1 day')), $companyId)) ?>" class="icon-btn" aria-label="পরের দিন">›</a>
    <?php endif; ?>
</div>
<?php $this->endSection(); ?>

<?php $this->section('content'); ?>
<p class="page-sub">ডেলিভারিম্যান যে ভাঙা/নষ্ট মাল ফেরত আনল</p>

<div class="chip-row" role="group" aria-label="কোম্পানি">
    <a href="<?= e($link($date, null)) ?>" class="chip <?= $companyId ? '' : 'is-active' ?>">সব কোম্পানি</a>
    <?php foreach ($companies as $c): ?>
        <a href="<?= e($link($date, $c['id'])) ?>" class="chip <?= $companyId === $c['id'] ? 'is-active' : '' ?>"><?= e($c['name']) ?></a>
    <?php endforeach; ?>
</div>

<section class="damage-kpis">
    <article class="dmg-kpi is-red">
        <span class="dmg-kpi-ic" aria-hidden="true">📦</span>
        <span class="dmg-kpi-l">গুদামে জমা ড্যামেজ · <?= e($coName) ?></span>
        <strong class="tabular"><?= $money($pendingTotal) ?></strong>
        <span class="dmg-kpi-s"><?= $pending === [] ? 'সব কোম্পানির খাতায় চলে গেছে' : 'কোম্পানি এখনো নেয়নি' ?></span>
    </article>
    <article class="dmg-kpi">
        <span class="dmg-kpi-ic" aria-hidden="true">🚚</span>
        <span class="dmg-kpi-l"><?= e(Bn::date($date)) ?>-এ ড্যামেজ এসেছে</span>
        <strong class="tabular"><?= $money($dayTotal) ?></strong>
        <span class="dmg-kpi-s"><?= Bn::digits(count($trips)) ?>টি ট্রিপ · <?= Bn::digits($dayShops) ?>টি দোকান</span>
    </article>
</section>

<div class="damage-trips">
    <?php foreach ($trips as $t): ?>
        <article class="damage-trip">
            <div class="damage-trip-head">
                <span class="avatar"><?= e(mb_substr((string) $t['dsr'], 0, 1)) ?></span>
                <span class="damage-trip-name"><b><?= e(Bn::digits($t['code'])) ?><?= $t['zone'] ? ' · ' . e($t['zone']) : '' ?></b><span class="muted small">ডেলিভারিম্যান <?= e($t['dsr']) ?> · <?= Bn::digits($t['shops']) ?>টি দোকান</span></span>
                <span class="damage-trip-total"><span class="muted small">মোট ড্যামেজ</span><b class="tabular"><?= Bn::money($t['amount']) ?></b></span>
            </div>
            <?php foreach ($t['companies'] as $c): ?>
                <details class="damage-co">
                    <summary>
                        <span class="damage-bar" style="background: <?= e($dot($c['name'])) ?>"></span>
                        <span class="damage-co-name"><b><?= e($c['name']) ?></b><span class="muted small"><?= Bn::digits(count($c['shops'])) ?>টি দোকান · চাপ দিলে দোকান দেখুন</span></span>
                        <b class="tabular"><?= Bn::money($c['amount']) ?></b>
                        <span class="damage-arr" aria-hidden="true">▾</span>
                    </summary>
                    <?php foreach ($c['shops'] as $s): ?>
                        <div class="damage-row"><span>🏪 <?= e($s['name']) ?> <span class="muted small">· <?= Bn::digits($s['pcs']) ?> পিস</span></span><b class="tabular"><?= Bn::money($s['amount']) ?></b></div>
                    <?php endforeach; ?>
                </details>
            <?php endforeach; ?>
        </article>
    <?php endforeach; ?>
    <?php if ($trips === []): ?>
        <div class="empty-state"><p>এই দিনে কোনো ড্যামেজ আসেনি 🎉</p></div>
    <?php endif; ?>
</div>
<?php $this->endSection(); ?>
