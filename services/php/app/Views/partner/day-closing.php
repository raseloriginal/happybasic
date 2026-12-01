<?php $this->extend('partner.layouts.main'); ?>

<?php
use App\Models\DayClosing;
use App\Support\Bn;

$c = $closing;
$p = $c['partner'];
$cnt = $c['counts'];
$cash = $c['cash'];
$pnl = $c['pnl'];
$trips = $c['trips'];
$srRows = $c['sr_oc'];
$variances = $c['variances'];

$money = static fn(float $v): string => Bn::money($v, true);
$signed = static fn(float $v): string => Bn::signedMoney($v, true);
$moneyCompact = static fn(float $v): string => '৳' . Bn::smartNum($v);
$signedCompact = static fn(float $v): string => ($v >= 0 ? '+৳' : '−৳') . Bn::smartNum(abs($v));

$prevDate = date('Y-m-d', strtotime($date . ' -1 day'));
$nextDate = date('Y-m-d', strtotime($date . ' +1 day'));
$today = date('Y-m-d');

$hasTrips = $cnt['trips'] > 0;
$allSettled = $hasTrips && $cnt['in_review'] === 0 && $cnt['dispatched'] === 0;
$noneSubmitted = $hasTrips && $cnt['settled'] === 0 && $cnt['in_review'] === 0;
$diff = (float) $cash['diff'];
$isShort = !$noneSubmitted && $diff < -0.004;
$isExcess = !$noneSubmitted && $diff > 0.004;
$isMatched = !$noneSubmitted && !$isShort && !$isExcess;

$diffLabel = $noneSubmitted ? 'জমা বাকি' : ($isShort ? 'কম' : ($isExcess ? 'বেশি' : 'মিলেছে'));
$diffClass = $noneSubmitted ? 'is-warn' : ($isShort ? 'is-danger' : ($isExcess ? 'is-warn' : 'is-ok'));
$diffBadge = $noneSubmitted ? 'badge-warning' : ($isShort ? 'badge-danger' : ($isExcess ? 'badge-warning' : 'badge-success'));

$expNote = $cash['expense_categories'] !== []
    ? implode(', ', $cash['expense_categories'])
    : 'কোনো খরচ নেই';

$receivedNote = $allSettled
    ? 'আপনি গুনে কনফার্ম করেছেন'
    : ($cnt['settled'] > 0
        ? Bn::num((int) $cnt['settled']) . 'টি সেটেল্ড' . ($cnt['in_review'] > 0 ? ' · ' . Bn::num((int) $cnt['in_review']) . 'টি কনফার্ম বাকি' : '') . ($cnt['dispatched'] > 0 ? ' · ' . Bn::num((int) $cnt['dispatched']) . 'টি রাস্তায়' : '')
        : ($cnt['in_review'] > 0 ? 'DM জমা দিয়েছে (কনফার্ম বাকি)' : 'এখনো জমা হয়নি'));

$partnerSubParts = array_values(array_filter([
    $p['address'] !== '' ? $p['address'] : null,
    $p['area'] !== '' && mb_stripos($p['address'], $p['area']) === false ? $p['area'] : null,
]));
$partnerSubtitle = ($partnerSubParts !== [] ? implode(', ', $partnerSubParts) . ' · ' : '') . config('app.name', 'HappyBasic') . ' Smart Partner';

// Cash breakdown rows shared between screen ledger and print sheet
$cashRows = [
    [
        'label' => 'গুদাম থেকে মাল বের',
        'note' => 'বিক্রির রেটে · ' . Bn::num((int) $cnt['trips']) . 'টি ট্রিপ',
        'amount' => (float) $cash['goods_out'],
        'sign' => 'base',
    ],
    [
        'label' => 'ভালো মাল ফেরত',
        'note' => $cash['return_pcs'] > 0
            ? ($allSettled ? 'গুদাম স্টকে ফিরেছে · ' : 'ফেরত আনুমানিক · ') . Bn::num((int) $cash['return_pcs']) . ' পিস'
            : 'কোনো ফেরত নেই',
        'amount' => -(float) $cash['goods_return'],
        'sign' => 'minus',
    ],
];
if (abs((float) $cash['stock_rate_adj']) >= 0.01) {
    $cashRows[] = [
        'label' => 'রেট / ফেরত সমন্বয়',
        'note' => 'অর্ডার রেট ও ফেরত গণনার পার্থক্য',
        'amount' => (float) $cash['stock_rate_adj'],
        'sign' => (float) $cash['stock_rate_adj'] >= 0 ? 'plus' : 'minus',
    ];
}
$cashRows[] = [
    'label' => 'ড্যামেজ',
    'note' => $cash['damage'] > 0 ? 'ডেলিভারিতে বাদ · কোম্পানি খাতায় ক্লেইম' : 'কোনো ড্যামেজ নেই',
    'amount' => -(float) $cash['damage'],
    'sign' => 'minus',
];
$cashRows[] = [
    'label' => 'নতুন বাকি দেওয়া',
    'note' => $cnt['due_shops'] > 0
        ? Bn::num((int) $cnt['due_shops']) . 'টি দোকান' . ($allSettled ? ' · পার্টনার অনুমোদিত' : '')
        : 'কোনো নতুন বাকি নেই',
    'amount' => -(float) $cash['new_due'],
    'sign' => 'minus',
];
$cashRows[] = [
    'label' => 'SR কমিশন',
    'note' => 'রেটের কমে বিক্রি',
    'amount' => -(float) $cash['sr_commission'],
    'sign' => 'minus',
];
$cashRows[] = [
    'label' => 'SR ওভার',
    'note' => 'রেটের বেশিতে বিক্রি',
    'amount' => (float) $cash['sr_over'],
    'sign' => 'plus',
];
$cashRows[] = [
    'label' => 'আগের বাকি আদায়',
    'note' => $cnt['prior_due_shops'] > 0 ? Bn::num((int) $cnt['prior_due_shops']) . 'টি দোকান থেকে' : 'কোনো আদায় নেই',
    'amount' => (float) $cash['prior_due'],
    'sign' => 'plus',
];
$cashRows[] = [
    'label' => 'DM খরচ',
    'note' => $expNote,
    'amount' => -(float) $cash['expenses'],
    'sign' => 'minus',
];

// Variance summary text (for both screen callout and print footer box)
$varianceItems = [];
foreach ($variances as $v) {
    $vAmt = $moneyCompact(abs((float) $v['diff']));
    $vDir = (float) $v['diff'] < 0 ? 'কম এসেছে' : 'বেশি এসেছে';
    $vText = "{$vAmt} {$vDir} (ট্রিপ " . Bn::num((int) $v['seq']) . " · {$v['dsr']})";
    if (!empty($v['note'])) {
        $vText .= ' · নোট: ' . $v['note'];
    }
    $varianceItems[] = $vText;
}
if ($cnt['dispatched'] > 0) {
    $varianceItems[] = Bn::num((int) $cnt['dispatched']) . 'টি ট্রিপ এখনো রাস্তায় (' . $moneyCompact((float) $cash['unsubmitted']) . ' জমা বাকি)';
}
if ($cnt['in_review'] > 0) {
    $varianceItems[] = Bn::num((int) $cnt['in_review']) . 'টি ট্রিপ পার্টনার কনফার্ম বাকি';
}
?>

<?php $this->section('topbar_actions'); ?>
<?php $this->endSection(); ?>

<?php $this->section('content'); ?>

<?php
$gap = $noneSubmitted ? 0.0 : $diff;
$hasGap = abs($gap) >= 0.01;
$closed = $lock !== null;
$fixOpts = $gap < 0 ? ['dm' => ['DM-এর নামে লিখুন', 'যার ট্রিপে কম, তার বেতনের খাতায় শর্ট হিসেবে যাবে'], 'loss' => ['খরচ হিসেবে লিখুন', 'দিনের লাভ থেকে বাদ যাবে']]
    : ['baki' => ['আগের বাকি থেকে এসেছে', 'কোনো দোকান বাকি দিয়েছে কিন্তু অ্যাপে তোলা হয়নি'], 'adv' => ['দোকানের অগ্রিম', 'পরের অর্ডারে কাটবে']];
$shortTrips = array_values(array_filter($trips, static fn(array $t): bool => $t['cash_diff'] !== null && abs((float) $t['cash_diff']) >= 0.01));
$canClose = $allSettled && !$closed;
$lossGap = $closed && $lock['gap_fix'] === 'loss' ? (float) $lock['gap_amount'] : 0.0;
$profit = (float) $pnl['net_profit'] + $lossGap;
$expected = (float) $cash['expected'];
$received = (float) $cash['received'] + ($noneSubmitted ? 0 : 0);

// Money bridge: goods out → … → expected cash
$steps = [];
foreach ($cashRows as $i => $r) {
    $steps[] = ['l' => $r['label'], 's' => $r['note'], 'v' => (float) $r['amount'], 'k' => $i === 0 ? 'start' : ''];
}
if (($c['warehouse']['paid'] ?? 0) > 0) {
    $steps[] = ['l' => 'গুদাম থেকে রেডি সেল', 's' => Bn::digits((string) $c['warehouse']['count']) . 'টি বিক্রি · নগদ পাওয়া', 'v' => (float) $c['warehouse']['paid'], 'k' => ''];
}
$shown = array_sum(array_column($steps, 'v'));
if (abs($expected - $shown) >= 0.5) {
    $steps[] = ['l' => 'রেডি সেল ও অন্যান্য', 's' => 'ভ্যান থেকে সরাসরি বিক্রি ইত্যাদি', 'v' => round($expected - $shown, 2), 'k' => ''];
}
$minus = array_filter($steps, static fn(array $s): bool => $s['k'] === '' && $s['v'] < 0);
$plus = array_filter($steps, static fn(array $s): bool => $s['k'] === '' && $s['v'] > 0);
$sumOf = static fn(array $a): float => (float) array_sum(array_column($a, 'v'));
$statusT = $closed ? '✓ দিন বন্ধ · ' . Bn::digits(date('h:i A', strtotime((string) $lock['closed_at']))) : (!$hasTrips ? 'আজ কোনো ট্রিপ নেই' : (!$allSettled ? 'ভ্যানের হিসাব বাকি' : ($hasGap ? 'মিলছে না · ' . $money(abs($gap)) : 'বন্ধ করার জন্য তৈরি')));
$statusTone = $closed ? 'ok' : (!$allSettled || $hasGap ? 'danger' : 'info');
?>
<div class="dc-screen dcx" data-date="<?= e($date) ?>" data-gap="<?= $gap ?>">
    <div class="dcx-top">
        <p class="page-sub"><?= e(Bn::fullDate($date)) ?> · গুদাম থেকে যা বের হলো, তার প্রতিটা টাকা কোথায় গেল</p>
        <span class="dcx-nav">
            <a href="<?= e(url('/partner/day-closing?date=' . $prevDate)) ?>" aria-label="আগের দিন">‹</a>
            <form method="GET" action="<?= e(url('/partner/day-closing')) ?>" data-spa-get><b><?= e(Bn::date($date)) ?></b><input type="date" name="date" value="<?= e($date) ?>" max="<?= e($today) ?>" data-auto-submit aria-label="তারিখ"></form>
            <?php if ($date < $today): ?><a href="<?= e(url('/partner/day-closing?date=' . $nextDate)) ?>" aria-label="পরের দিন">›</a><?php else: ?><span>›</span><?php endif; ?>
        </span>
        <span class="dcx-status tone-box-<?= $statusTone ?>"><?= e($statusT) ?></span>
    </div>

    <?php if (!$hasTrips): ?>
        <div class="stl-note">এই দিনে কোনো ট্রিপ নেই।</div>
    <?php else: ?>

    <section class="dcx-kpis">
        <article class="dm-k is-brand"><span>গুদাম থেকে বের</span><b><?= $money((float) $cash['goods_out']) ?></b><small><?= Bn::num((int) $cnt['trips']) ?>টি ট্রিপ · বিক্রির রেটে</small></article>
        <article class="dm-k"><span>হাতে এলো</span><b><?= $money((float) $cash['received']) ?></b><small>জমার কথা ছিল <?= $money($expected) ?></small></article>
        <article class="dm-k tone-box-<?= $noneSubmitted ? 'warn' : ($hasGap ? ($closed ? 'warn' : 'danger') : 'ok') ?>"><span><?= $noneSubmitted ? 'জমা বাকি' : ($gap < 0 ? 'কম এসেছে' : ($gap > 0 ? 'বেশি এসেছে' : 'মিলেছে')) ?></span><b><?= $money(abs($gap)) ?></b>
            <small><?= $noneSubmitted ? 'DM-রা এখনো জমা দেয়নি' : ($hasGap ? ($closed ? 'সমাধান: ' . e(DayClosing::GAP_FIXES[$lock['gap_fix']] ?? '') : 'সমাধান বাকি') : 'কোনো গরমিল নেই') ?></small></article>
        <article class="dm-k tone-box-ok"><span>আজকের নিট লাভ<?= $pnl['is_estimated'] ? ' (আনুমানিক)' : '' ?></span><b><?= $signed($profit) ?></b><small>মার্জিন থেকে খরচ, ড্যামেজ, ফি বাদে</small></article>
    </section>

    <?php if (!$allSettled): ?>
    <section class="dcx-warn tone-box-warn"><b>⏳ সব ভ্যানের হিসাব এখনো শেষ হয়নি</b>
        <span><?= Bn::num((int) $cnt['dispatched']) ?>টি রাস্তায় · <?= Bn::num((int) $cnt['in_review']) ?>টি কনফার্ম বাকি · সব কনফার্ম হলে দিন বন্ধ করা যাবে</span>
        <a href="<?= e(url('/partner/settlements?date=' . $date)) ?>" class="mm-go">ভ্যানের হিসাব ›</a></section>
    <?php elseif ($hasGap && !$closed): ?>
    <section class="dcx-gap">
        <div class="dcx-gap-h"><h2><?= $gap < 0 ? 'হিসাব মিলছে না · কম এসেছে' : 'হিসাব মিলছে না · বেশি এসেছে' ?></h2><b><?= $money(abs($gap)) ?></b></div>
        <span><?php foreach ($shortTrips as $t): ?><?= e(Bn::digits($t['code'])) ?> (<?= e($t['dsr']) ?>) জমার কথা <?= $money((float) $t['expected_cash']) ?>, দিয়েছে <?= $money((float) $t['received_cash']) ?><?= $t['dsr_note'] ? '। DM-এর নোট: “' . e($t['dsr_note']) . '”' : '' ?>। <?php endforeach; ?></span>
        <span class="dcx-gap-q">দিন বন্ধ করার আগে একটা বাছুন:</span>
        <div class="dcx-fixes"><?php foreach ($fixOpts as $k => [$t, $d]): ?><button type="button" class="dcx-fix" data-fix="<?= $k ?>" aria-pressed="false"><b><?= $t ?></b><small><?= $d ?></small></button><?php endforeach; ?></div>
    </section>
    <?php endif; ?>

    <section class="dcx-card">
        <div class="dcx-h"><h2>১ · টাকা মিলান</h2><small>উপর থেকে নিচে পড়ুন · লাল = বাদ, সবুজ = যোগ</small></div>
        <div class="dcx-start"><span><b>গুদাম থেকে মাল বের</b><small>বিক্রির রেটে · <?= Bn::num((int) $cnt['trips']) ?>টি ট্রিপ</small></span><b><?= $money((float) $cash['goods_out']) ?></b></div>
        <div class="dcx-cols">
            <div class="dcx-col is-minus"><div class="dcx-col-h"><span>− বাদ গেল</span><b><?= $signed($sumOf($minus)) ?></b></div>
                <?php foreach ($minus as $m): ?><div class="dcx-line"><span><b><?= e($m['l']) ?></b><small><?= e($m['s']) ?></small></span><b><?= $signed($m['v']) ?></b></div><?php endforeach; ?></div>
            <div class="dcx-col is-plus"><div class="dcx-col-h"><span>+ যোগ হলো</span><b><?= $signed($sumOf($plus)) ?></b></div>
                <?php foreach ($plus as $m): ?><div class="dcx-line"><span><b><?= e($m['l']) ?></b><small><?= e($m['s']) ?></small></span><b><?= $signed($m['v']) ?></b></div><?php endforeach; ?>
                <?php if ($plus === []): ?><p class="muted small">কিছু যোগ হয়নি</p><?php endif; ?></div>
        </div>
        <div class="dcx-eq">
            <div><small>= হাতে আসার কথা</small><b><?= $money($expected) ?></b></div>
            <div><small>আসলে হাতে এলো</small><b><?= $noneSubmitted ? '—' : $money((float) $cash['received']) ?></b></div>
            <div class="tone-box-<?= $noneSubmitted ? 'warn' : ($hasGap ? ($closed ? 'warn' : 'danger') : 'ok') ?>"><small><?= $noneSubmitted ? 'জমা বাকি' : ($hasGap ? ($gap < 0 ? 'কম এসেছে' : 'বেশি এসেছে') : 'মিলেছে ✓') ?></small><b><?= $money(abs($gap)) ?></b></div>
        </div>
    </section>

    <section class="dcx-card">
        <div class="dcx-h"><h2>২ · কোন DM কত জমা দিল</h2></div>
        <div class="dcx-dms">
            <?php foreach ($trips as $t): $df = $t['received_cash'] !== null ? (float) $t['cash_diff'] : null; $cut = (float) $t['return_base'] + (float) $t['damage'] + (float) $t['new_due'] + (float) $t['expense']; ?>
            <article class="dcx-dm">
                <div class="dcx-dm-h"><span class="bk-av tone-box-info"><?= e(mb_substr($t['dsr'], 0, 1)) ?></span><span><b><?= e($t['dsr']) ?></b><small><?= e(Bn::digits($t['code'])) ?></small></span>
                    <span class="mm-st tone-box-<?= $df === null ? 'warn' : (abs($df) < 0.01 ? 'ok' : 'danger') ?>"><?= $df === null ? 'জমা বাকি' : (abs($df) < 0.01 ? '✓ মিলেছে' : $signed($df)) ?></span></div>
                <div class="dcx-dm-l"><span>মাল বের</span><b><?= $money((float) $t['load_base']) ?></b></div>
                <div class="dcx-dm-l"><span>বাদ (ফেরত · ড্যামেজ · বাকি · খরচ)</span><b class="tone-danger">−<?= $money($cut) ?></b></div>
                <div class="dcx-dm-l"><span>আগের বাকি আদায়</span><b class="tone-ok">+<?= $money((float) $t['prior_due']) ?></b></div>
                <div class="dcx-dm-f"><span><small>জমার কথা</small><b><?= $money((float) $t['expected_cash']) ?></b></span>
                    <span class="tone-box-<?= $df === null ? 'warn' : (abs($df) < 0.01 ? 'ok' : 'danger') ?>"><small>জমা দিল</small><b><?= $t['received_cash'] !== null ? $money((float) $t['received_cash']) : '—' ?></b></span></div>
            </article>
            <?php endforeach; ?>
        </div>
    </section>

    <div class="dcx-two">
        <section class="dcx-card">
            <div class="dcx-h"><h2>SR ওভার / কমিশন · আজ</h2></div>
            <div class="dcx-sr dcx-sr-h"><span>SR</span><span>বিক্রি</span><span>নিট</span></div>
            <?php foreach ($srRows as $s): ?>
                <div class="dcx-sr"><span><b><?= e($s['sr_name']) ?></b><small><?= e($s['company']) ?> · <?= Bn::num((int) $s['orders']) ?>টি মেমো</small></span><span><?= $money((float) $s['sales_sr']) ?></span>
                    <b class="<?= $s['net_oc'] >= 0 ? 'tone-ok' : 'tone-danger' ?>"><?= $signed((float) $s['net_oc']) ?></b></div>
            <?php endforeach; ?>
            <?php if ($srRows === []): ?><p class="muted small">আজ কোনো SR বিক্রি নেই।</p><?php endif; ?>
            <small class="muted">নিট মাস শেষে SR-এর বেতনের সাথে সমন্বয় হবে</small>
        </section>
        <section class="dcx-card">
            <div class="dcx-h"><h2>৩ · আজকের লাভ</h2><small>যা ডেলিভারি হয়েছে তার উপর · কেনা দাম লট থেকে</small></div>
            <?php foreach ([
                ['ডেলিভারি হওয়া মালের বিক্রি (রেটে)', $money((float) $pnl['delivered_base']), ''],
                ['কেনা দাম (FIFO)', '−' . $money((float) $pnl['fifo_cost']), 'tone-danger'],
                ['মার্জিন (' . Bn::digits((string) $pnl['margin_pct']) . '%)', $money((float) $pnl['gross_margin']), 'tone-ok'],
                ['DM খরচ', '−' . $money((float) $pnl['expenses']), 'tone-danger'],
                ['ড্যামেজ (ক্লেইম বাদে)', '−' . $money((float) $pnl['damage_net']), 'tone-danger'],
                ['Happy ফি', '−' . $money((float) $pnl['platform_fee']), 'tone-danger'],
            ] as [$l, $v, $cls]): ?>
                <div class="dcx-pl"><span><?= $l ?></span><b class="<?= $cls ?>"><?= $v ?></b></div>
            <?php endforeach; ?>
            <?php if ($lossGap): ?><div class="dcx-pl"><span>ক্যাশ গরমিল (খরচ হিসেবে)</span><b class="tone-danger"><?= $signed($lossGap) ?></b></div><?php endif; ?>
            <div class="dcx-pl is-total"><span>আজকের নিট লাভ</span><b><?= $signed($profit) ?></b></div>
        </section>
    </div>

    <section class="dcx-close <?= $closed ? 'is-closed' : ($canClose && !$hasGap ? 'is-ready' : '') ?>" data-close-box>
        <div><b><?= $closed ? 'আজকের দিন বন্ধ হয়েছে' : 'দিন বন্ধ করুন' ?></b>
            <small data-close-sub><?= $closed ? 'হিসাব লক · বদলাতে হলে “আবার খুলুন” চাপুন' : (!$allSettled ? 'আগে সব ভ্যানের হিসাব কনফার্ম করুন' : ($hasGap ? 'আগে উপরের গরমিলের একটা সমাধান বাছুন' : 'সব ট্রিপ সেটেল্ড · হিসাব মিলেছে')) ?></small></div>
        <span class="dcx-close-act">
            <button type="button" class="bk-sec" data-print-page>🖨 দিনের ইনভয়েস</button>
            <?php if ($closed): ?><button type="button" class="bk-sec" data-dc-reopen>আবার খুলুন</button>
            <?php else: ?><button type="button" class="stl-confirm" data-dc-close data-ready="<?= $canClose ? 1 : 0 ?>" <?= $canClose && !$hasGap ? '' : 'disabled' ?>>দিন বন্ধ করুন</button><?php endif; ?>
        </span>
    </section>
    <?php endif; ?>
</div>

<!-- =======================================================================
     PRINT-ONLY A4 DAY CLOSING SHEET (Matches formal Day Closing voucher)
     ======================================================================= -->
<section class="dc-print" aria-label="ডে ক্লোজিং প্রিন্ট শিট">
    <header class="dcp-header">
        <div class="dcp-brand">
            <?php if (!empty($currentPartner['logo_path'])): ?><img class="print-logo" src="<?= e(url((string) $currentPartner['logo_path'])) ?>" alt=""><?php endif; ?>
            <h1><?= e($p['name']) ?></h1>
            <p><?= e($partnerSubtitle) ?></p>
        </div>
        <div class="dcp-meta">
            <div class="dcp-doc-title">DAY CLOSING</div>
            <div class="dcp-doc-sub">দিনের হিসাব</div>
            <div class="dcp-doc-line">নং: <?= e(Bn::digits($c['code'])) ?></div>
            <div class="dcp-doc-line">তারিখ: <?= e(Bn::fullDate($date)) ?></div>
        </div>
    </header>

    <div class="dcp-kpis">
        <div class="dcp-kpi">
            <span>গুদাম থেকে বের</span>
            <strong class="tabular"><?= $moneyCompact((float) $cash['goods_out']) ?></strong>
        </div>
        <div class="dcp-kpi">
            <span>হাতে আসার কথা</span>
            <strong class="tabular"><?= $moneyCompact((float) $cash['expected']) ?></strong>
        </div>
        <div class="dcp-kpi">
            <span>হাতে এলো</span>
            <strong class="tabular"><?= $moneyCompact((float) $cash['received']) ?></strong>
        </div>
        <div class="dcp-kpi">
            <span><?= e($diffLabel) ?></span>
            <strong class="tabular"><?= $isMatched ? '✓ ৳০' : $moneyCompact(abs($diff)) ?></strong>
        </div>
    </div>

    <!-- 1. Cash Account -->
    <div class="dcp-section">
        <h2>১. টাকার হিসাব</h2>
        <table class="dcp-table">
            <thead>
                <tr>
                    <th style="width: 34px;">ক্র.</th>
                    <th style="width: 32%;">বিবরণ</th>
                    <th>নোট</th>
                    <th class="text-right" style="width: 115px;">টাকা (৳)</th>
                </tr>
            </thead>
            <tbody>
                <?php $sl = 0; foreach ($cashRows as $row): $sl++; ?>
                    <?php
                    $amt = (float) $row['amount'];
                    if ($row['sign'] === 'base') {
                        $txt = $moneyCompact(abs($amt));
                    } elseif (abs($amt) < 0.01) {
                        $txt = '৳০';
                    } else {
                        $txt = ($amt > 0 ? '+' : '−') . $moneyCompact(abs($amt));
                    }
                    ?>
                    <tr>
                        <td class="tabular"><?= Bn::num($sl) ?></td>
                        <td><?= e($row['label']) ?></td>
                        <td class="dcp-note"><?= e($row['note']) ?></td>
                        <td class="text-right tabular"><?= $txt ?></td>
                    </tr>
                <?php endforeach; ?>
                <tr class="dcp-row-total">
                    <td class="tabular"><?= Bn::num(++$sl) ?></td>
                    <td><strong>হাতে আসার কথা</strong></td>
                    <td class="dcp-note">সিস্টেমের হিসাব</td>
                    <td class="text-right tabular"><strong><?= $moneyCompact((float) $cash['expected']) ?></strong></td>
                </tr>
                <tr class="dcp-row-total">
                    <td class="tabular"><?= Bn::num(++$sl) ?></td>
                    <td><strong>আসলে হাতে এলো</strong></td>
                    <td class="dcp-note"><?= e($receivedNote) ?></td>
                    <td class="text-right tabular"><strong><?= $moneyCompact((float) $cash['received']) ?></strong></td>
                </tr>
            </tbody>
        </table>
    </div>

    <!-- 2. DM / Trip Summary -->
    <div class="dcp-section">
        <h2>২. DM / ট্রিপ অনুযায়ী</h2>
        <table class="dcp-table">
            <thead>
                <tr>
                    <th>DM · ট্রিপ</th>
                    <th class="text-right">মাল বের</th>
                    <th class="text-right">ফেরত</th>
                    <th class="text-right">বাকি</th>
                    <th class="text-right">খরচ</th>
                    <th class="text-right">জমার কথা</th>
                    <th class="text-right">জমা দিল</th>
                    <th class="text-right">পার্থক্য</th>
                </tr>
            </thead>
            <tbody>
                <?php if ($trips === []): ?>
                    <tr><td colspan="8" class="dcp-note">এই তারিখে কোনো ট্রিপ নেই।</td></tr>
                <?php else: ?>
                    <?php foreach ($trips as $t): ?>
                        <?php $tDiff = $t['cash_diff']; ?>
                        <tr>
                            <td><?= e($t['dsr']) ?> · ট্রিপ <?= Bn::num((int) $t['seq']) ?></td>
                            <td class="text-right tabular"><?= $moneyCompact((float) $t['load_base']) ?></td>
                            <td class="text-right tabular"><?= $moneyCompact((float) $t['return_base']) ?></td>
                            <td class="text-right tabular"><?= $moneyCompact((float) $t['new_due']) ?></td>
                            <td class="text-right tabular"><?= $moneyCompact((float) $t['expense']) ?></td>
                            <td class="text-right tabular"><?= $moneyCompact((float) $t['expected_cash']) ?></td>
                            <td class="text-right tabular"><strong><?= $t['received_cash'] !== null ? $moneyCompact((float) $t['received_cash']) : '—' ?></strong></td>
                            <td class="text-right tabular">
                                <?php if ($tDiff === null): ?>
                                    বাকি
                                <?php elseif (abs((float) $tDiff) < 0.01): ?>
                                    ✓
                                <?php else: ?>
                                    <?= $signedCompact((float) $tDiff) ?>
                                <?php endif; ?>
                            </td>
                        </tr>
                    <?php endforeach; ?>
                <?php endif; ?>
            </tbody>
        </table>
    </div>

    <!-- 3. SR Over/Commission + 4. Today's Profit & Loss -->
    <div class="dcp-two-col">
        <div class="dcp-section">
            <h2>৩. SR ওভার / কমিশন</h2>
            <table class="dcp-table">
                <thead>
                    <tr>
                        <th>SR</th>
                        <th class="text-right">বিক্রি</th>
                        <th class="text-right">নিট</th>
                    </tr>
                </thead>
                <tbody>
                    <?php if ($srRows === []): ?>
                        <tr><td colspan="3" class="dcp-note">কোনো SR বিক্রি নেই।</td></tr>
                    <?php else: ?>
                        <?php foreach ($srRows as $sr): ?>
                            <tr>
                                <td><?= e($sr['sr_name']) ?></td>
                                <td class="text-right tabular"><?= $moneyCompact((float) $sr['sales_sr']) ?></td>
                                <td class="text-right tabular">
                                    <?= abs((float) $sr['net_oc']) < 0.01 ? '৳০' : $signedCompact((float) $sr['net_oc']) ?>
                                </td>
                            </tr>
                        <?php endforeach; ?>
                    <?php endif; ?>
                </tbody>
            </table>
        </div>

        <div class="dcp-section">
            <h2>৪. আজকের লাভ-ক্ষতি</h2>
            <table class="dcp-table">
                <tbody>
                    <tr>
                        <td>ডেলিভারি হওয়া মালের বিক্রি (রেটে)</td>
                        <td class="text-right tabular"><?= $moneyCompact((float) $pnl['delivered_base']) ?></td>
                    </tr>
                    <tr>
                        <td>কেনা দাম বাদে মার্জিন (গড় <?= Bn::digits($pnl['margin_pct']) ?>%)</td>
                        <td class="text-right tabular"><?= $moneyCompact((float) $pnl['gross_margin']) ?></td>
                    </tr>
                    <tr>
                        <td>DM খরচ</td>
                        <td class="text-right tabular"><?= $pnl['expenses'] > 0 ? '−' . $moneyCompact((float) $pnl['expenses']) : '৳০' ?></td>
                    </tr>
                    <tr>
                        <td>ড্যামেজ<?= $pnl['damage_claim'] > 0 ? ' (ক্লেইম বাদে নিট)' : '' ?></td>
                        <td class="text-right tabular"><?= $pnl['damage_net'] > 0 ? '−' . $moneyCompact((float) $pnl['damage_net']) : '৳০' ?></td>
                    </tr>
                    <tr>
                        <td>Happy ফি<?= $pnl['avg_fee_rate'] > 0 ? ' (প্রতি লাখ ' . $moneyCompact((float) $pnl['avg_fee_rate']) . ')' : '' ?></td>
                        <td class="text-right tabular"><?= $pnl['platform_fee'] > 0 ? '−' . $moneyCompact((float) $pnl['platform_fee']) : '৳০' ?></td>
                    </tr>
                    <tr class="dcp-row-total">
                        <td><strong>আজকের নিট লাভ</strong></td>
                        <td class="text-right tabular"><strong><?= $moneyCompact((float) $pnl['net_profit']) ?></strong></td>
                    </tr>
                </tbody>
            </table>
        </div>
    </div>

    <!-- Bottom Variance / Match Box -->
    <div class="dcp-variance-box">
        <?php if ($varianceItems !== []): ?>
            <strong>গরমিল:</strong> <?= e(implode(' · ', $varianceItems)) ?>
        <?php else: ?>
            <strong>হিসাব ঠিক আছে:</strong> সব ট্রিপের ক্যাশ ও মাল সঠিকভাবে মিলেছে।
        <?php endif; ?>
    </div>

    <!-- Signatures -->
    <footer class="dcp-signatures">
        <div><span>হিসাবরক্ষক / ম্যানেজার</span></div>
        <div><span>পার্টনার স্বাক্ষর</span></div>
        <div><span>Happy অডিট</span></div>
    </footer>
</section>

<?php $this->endSection(); ?>
